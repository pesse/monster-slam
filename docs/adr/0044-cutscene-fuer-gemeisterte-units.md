# ADR 0044 — Cutscene als Belohnung für eine gemeisterte Unit

Status: **Angenommen** · Datum: 2026-12-23 · ergänzt ADR 0040, 0043

## Kontext

Die höchste Festungsstufe gibt es ab 75 % der Wörter. Für die letzten Wörter einer Unit fehlt
ein eigener Lohn. Eine kurze, lustige Szene soll ihn geben, ohne das Tippen zu unterbrechen
und ohne den Erfolg erst viel später zu feiern.

## Entscheidung

1. **Auslöser sind 100 % der Unit**, gezählt wie bei der Festung (`FortressTier`, mit
   Fachbegriffen, ohne Boni), nicht der einzelne Teil. Die Regel steht in `UnitCutscene`.
2. **Gezeigt wird sie am Ende der gewonnenen Welle**, nach der Auflösung und vor dem Ergebnis
   mit der Schatzkiste (`Fight._conclude`). Geprüft wird erst dort, weil ein Fehler ein
   gemeistertes Wort zurückwerfen kann.
3. **Die Gebietskarte holt nach**, was am Wellenende nicht lief: Units, die schon vorher voll
   waren, eine gefallene Festung, Bosskampf, Testliste.
4. **Einmal je Unit und Profil von selbst**, auch wenn die Unit wieder unter 100 % fällt.
   Danach gibt es auf der Gebietskarte einen Knopf zum Wiederansehen.
   Im Debug-Build steht er bei jeder Unit mit Cutscene; vor 100 % gilt sie damit nicht als
   gesehen.
5. **Jede dieser Units hat einen eigenen versteckten Erfolg** (`cutscene_<book>/<unit>`). Er
   kommt mit dem Beginn der Szene, seine Einblendung liegt darüber. Er ist zugleich der
   Vermerk „gesehen“, Überspringen zählt also als gesehen. Der Titel gehört zur Unit
   und spielt auf ihre Landschaft an, das Bild gehört zur Szene (`cutscene_<name>.webp`).
6. **Welche Unit welche Szene hat, steht in `map.json`** (`cutscenes`: Unit -> `scene` und
   `title`). Handlung
   und Kulisse sind getrennt: `scenes/cutscenes/<name>.tscn` spielt vor
   `scenes/cutscenes/sets/<thema>.tscn`, gewählt nach dem Kampfthema der Unit. Ohne passende
   Kulisse gilt die eingebaute.
7. **Eigene 3D-Welt über der laufenden Szene** (`CutscenePlayer`) statt eines Szenenwechsels:
   der Kampf bleibt stehen, wie er ist. Das 3D darunter ist so lange aus, die Musik hält an
   (`Music.held`) und läuft danach an derselben Stelle weiter. Es wird
   sofort dunkel; Laden und Vorwärmen zeigen beim ersten Mal den Ladebalken des Kampfstarts
   (`WarmupProgress`), weil das Übersetzen der Shader einige Sekunden dauern kann. Ab 75 % der
   Unit erledigt das schon der Kampfstart hinter seinem Schleier (`CutscenePlayer.prepare`).
   Überspringen geht nach einer Sekunde, damit das Enter der letzten
   Antwort nicht zählt.

## Folgen

- Der Eintrag in `map.json` kommt mit dem Karten-Pack. Ältere Versionen des Spiels übergehen
  ihn, ein Name ohne Szene in der installierten Version bleibt wirkungslos.
- Neue Kulissen baut `scenes/dev/cutscene_set_forge.tscn`, angesehen werden sie in
  `scenes/dev/cutscene_lab.tscn`.
