# ADR 0035 — Wehrgang: Fachbegriffe als Multiple Choice

Status: **Angenommen** · Datum: 2026-12-13

## Kontext

Manche Inhalte sind keine Vokabeln, sondern Fachbegriffe mit einer Definition, etwa aus
Sozialkunde („Solidaritätsprinzip“) oder Grammatikbegriffe im Sprachbuch. Eine Definition
lässt sich nicht abtippen, und Zeitdruck hilft beim Verstehen nicht. Gefragt ist
Wiedererkennen: Welche Definition gehört zu welchem Begriff?

## Entscheidung

1. **Eigene Kategorie `terms`.** Eine Datei je Unit enthält Themen, jedes Thema seine
   Begriffe (Format: `docs/ADDING_CONTENT.md`, „Fachbegriff“). Begriffe sind keine Lexeme:
   Sie erzeugen keine Tipp-Aufgaben und zählen nicht zur Festungsstufe der
   Vokabeln; die Stufe einer Unit nur mit Begriffen kommt aus ihnen (Punkt 9). Sie liegen
   wie alle Sprachdaten im Submodule und in den Packs. Ein Pack, der Begriffe trägt, hebt
   sein `min_app_version` auf die App, die `terms/` kennt: Ein älterer Installer verwirft
   die unbekannte Kategorie.
2. **Zwei Aufgaben je Begriff:** `term:term_to_def:<id>` (Begriff am Monster, vier
   Definitionen zur Wahl) und `term:def_to_term:<id>` (Definition am Monster, vier Begriffe
   zur Wahl). Lernstand und Fälligkeit gehen durch `PlayerProgress.record` wie jede
   Aufgabe, ohne eigene Regel.
   Trägt ein Begriff `scenarios`, kommt `term:scenario_to_term:<id>` dazu: ein zufälliges
   Fallbeispiel am Monster, vier Begriffe zur Wahl (K2-Fragen der ISTQB-Prüfung).
   Gemeistert ist ein Begriff, wenn alle seine Aufgaben sitzen: beide Richtungen und, wo er
   Fallbeispiele hat, auch diese, wie ein unregelmäßiges Verb erst mit seinen Formen
   (ADR 0009). Sonst misst die Stufe nur das Wiedererkennen der Definition (K1).
3. **Falsche Antworten.** Begriff → Definition nimmt zuerst die `wrong_definitions` des
   Begriffs, dann die Definitionen anderer Begriffe desselben Themas, dann der übrigen
   Unit. Definition → Begriff und Fallbeispiel → Begriff nehmen andere Begriffe in derselben
   Reihenfolge, vorneweg die aus `confused_with`. Die vier
   Karten werden einmal gemischt und bleiben am Monster, bis es fällt (`TermQuiz`).
4. **Nur der erste Versuch zählt.** Eine falsche Wahl: Das Monster schießt mit der Armbrust,
   die Burg verliert `MISS_DAMAGE`, und das Monster bleibt stehen. Die gewählte Karte ist
   danach gesperrt, die Lösung wird nicht verraten. Der Spieler kann es später erneut
   anwählen. Verbucht wird nur der erste Versuch je Monster: Ein Treffer beim zweiten
   Anlauf erledigt das Monster, zählt für den Lernstand aber nichts. Sonst ließe sich
   Meisterung erraten.
   Aufgelöst wird nach der Welle, auch wenn die Mauer fällt: `LeakReveal` aus dem
   Wellenkampf zeigt jede Frage mit einem Versuch samt richtiger Antwort, die mit falschem
   ersten Versuch zuerst. Nicht angewählte bleiben verborgen. Gespeichert ist die Welle schon
   davor. Eine Karte steht im Durchlauf höchstens `max_hold_time`: Der Spieler hat die Frage
   gerade gelesen und kann danach frei blättern.
5. **Wellen ohne Zeitdruck.** Die erste Welle stellt `WAVE_SIZE` Monster auf, nach je
   `WAVES_PER_EXTRA` Wellen kommt eines dazu (5, 5, 6, 6, 7, 7), nie zwei zu
   demselben Begriff (die eine Frage verriete die andere). Gewählt wird nach Bedarf wie im
   Wellenkampf (ADR 0018): Gewicht 1 − c, mindestens 0,05, ein neuer Begriff 1, ohne
   Zurücklegen im Lauf. Der Lauf endet, wenn jede Frage seines Pools einmal dran war,
   spätestens nach `MAX_WAVES` Wellen, oder wenn die Burg fällt.
6. **Ein Maß.** Punkte und Erfahrung je Treffer kommen aus `t - c` wie im Wellenkampf
   (`WaveGenerator.reward_of`, `Experience.for_monster`); `t` ist die Grundschwierigkeit
   der Richtung (`TermQuiz.DIFFICULTY`). Am Ende jeder Welle gibt es die Schatzkiste aus
   `ChestReward.for_wave`, Fehlwürfe zählen dort als durchgelassen. Der Schaden eines
   Fehlschusses ist fest: Er misst keine Schwierigkeit.
7. **Ein Ort auf der Karte.** Jede Unit mit Begriffen bekommt den Ort `rampart`
   (`MapLevel.KIND_RAMPART`). Er steht allein wie der Boss, wird nicht gerastet und hat
   keine Zauber. Hat `map.json` keinen Punkt dafür, steht er neben dem Boss. Eine Unit nur
   mit Begriffen (ein Fach ohne Vokabeln) hat nur Wehrgänge.
   Hat eine Unit mehrere Themen und setzt die Karte für mindestens eines einen Punkt
   `rampart/<thema-id>`, bekommt jedes Thema wie ein Teil einen eigenen Ort,
   der nur seine Begriffe fragt; `rampart` fragt alle. Themen lassen sich zusammen wählen,
   nicht mit Teilen oder Boni. Falsche Karten und die Festungsstufe kommen immer aus der
   ganzen Unit. Ohne eigenen Punkt stehen die Themen in einer Reihe neben `rampart`. Ohne
   jeden Themenpunkt bleibt es bei `rampart` allein (so bei `gk10`).
8. **Gespeichert wird an der Wellengrenze** (ADR 0024) wie im Wellenkampf.
9. **Die Festung des Wehrgangs.** Der Spieler steht auf dem `FortressModel` des Kampfs. Seine
   Stufe kommt aus den Begriffen der Unit: Anteil der gemeisterten (Punkt 2) an
   den Schwellen von `FortressTier.tier_for`. Gerechnet wird sie nur in
   `FortressTier.term_group`, für den Wehrgang wie für die Karten. Hat die Unit keine Wörter,
   ist das auch ihre Stufe in Buchwahl, Buchkarte und Gebietskarte
   (`FortressTier.with_term_units`); hat sie welche, zählen dort die Wörter. Die Mauer hat
   `max_health` aus `SkillBook.bonuses()` plus `FortressTier.health_bonus`, ohne Rüstung.
   Die Kopfleiste ist die des Kampfs (`hud.tscn`), sie liest den Stand aus `GameState`.

10. **Lernziele.** Ein Thema kann die Lernziele seines Lehrplans führen (`objectives` mit
   Stufe und Überschrift, `source` mit Fassung), jeder Begriff nennt dann eines davon
   (`objective`). Die Tabelle enthält alle, auch die ohne Begriff, damit sich Abdeckung
   rechnen lässt. Die Fassung steht in der Id (`ctfl4:…`), eine neue Lehrplanfassung
   bekommt eigene Ids. Das Lernziel steht nur auf der Auflösungskarte und in der Statistik,
   nie während der Frage: Es verriete das Thema. Die K-Stufe gehört zum Lernziel und ist kein
   Maß der Frage. Den Text baut nur `TermQuiz.objective_line`.

## Folgen

- Spur, Sitzungslog, Erfolge und die Feier beim Meistern hören den Wehrgang noch nicht,
  bis auf die Kampfzeit je Welle (`battle_timed` mit `kind` "rampart"):
  Er sendet keine Signale des Wellenkampfs. Kommt das dazu, bekommt der EventBus eigene
  Signale und `TraceSanitizer` die Felder.
- Die Statistik mit Sprachfilter zählt die Begriffe nicht mit
  (`Lexeme.language_of_learnable` kennt sie nicht); ohne Filter sind sie dabei.
- Ein Fach ohne Vokabeln braucht für die Buchwahl eine Karte (`assets/maps/<buch>/`) mit
  `naming.title` und einen eigenen offenen Pack; das erste ist `gk10`
  (Gemeinschaftskunde 10). Buchwahl und Buchkarte nehmen seine Units über
  `FortressTier.with_term_units` dazu. `FortressTier.unit_tiers` bleibt bei den Wörtern:
  Kampf und Erfolge rechnen damit.
- Die Statistik zeigt je Unit mit Begriffen einen eigenen Balken aus derselben
  `FortressTier.term_group` wie der Wehrgang. Eine Unit ohne Wörter steht dort unabhängig
  von „Bücher & Units“, weil der Expertenmodus sie nicht zur Wahl stellt.
- Der Spieler steht fest auf der Zinne, ohne Ich-Sicht-Fähigkeiten. Ziehen mit der Maus
  schwenkt die Kamera in Grenzen (`PAN_YAW`, `PAN_PITCH`), die Wahl eines Monsters stellt es
  in die Bildmitte, eine neue Welle blickt wieder geradeaus. Die
  Landschaft ist die des Kampfs im Thema der Unit (`BattleScenery`), die Monster stehen
  still auf bis zu sieben Plätzen in einem Bogen, alle vor der Mauerfront. Die äußersten
  liegen knapp 50° neben der Blickachse: weiter außen verdecken Eckturm und Gerüst die Sicht.
  Auf den Sichtlinien wachsen keine Bäume (`BattleScenery.sight_spots`). Die Monster tragen kein Schild: gewählt wird per Klick
  auf das Monster, die Frage steht in der Blase. Nach einem Fehlschuss bleibt die Auswahl
  auf dem Monster, nach einem Treffer ist keins gewählt; solange steht der
  Knopf „Nächstes Monster“ da. Geschossen wird mit dem `Bow` der
  Ich-Sicht.
