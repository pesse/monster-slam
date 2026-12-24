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
   die Burg nimmt Schaden (`RampartForm.miss_damage`, Punkt 6), und das Monster bleibt stehen. Die gewählte Karte ist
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
   demselben Begriff (die eine Frage verriete die andere). Gewählt wird wie im
   Wellenkampf (ADR 0018, Punkt 3: Bedarf × Dringlichkeit, Anteil der neuen), ohne
   Zurücklegen im Lauf. Der Lauf endet, wenn jede Frage seines Pools einmal dran war,
   spätestens nach `MAX_WAVES` Wellen, oder wenn die Burg fällt.
6. **Ein Maß.** Punkte und Erfahrung je Treffer kommen aus `t - c` wie im Wellenkampf
   (`WaveGenerator.reward_of`, `Experience.for_monster`); `t` ist die Grundschwierigkeit
   der Richtung (`TermQuiz.DIFFICULTY`). Am Ende jeder Welle gibt es die Schatzkiste aus
   `ChestReward.for_wave`, Fehlwürfe zählen dort als durchgelassen. Der Schaden eines
   Fehlschusses hängt nur an der Welle: `MISS_DAMAGE` in der ersten, je weitere
   `MISS_DAMAGE_PER_WAVE` mehr (10, 14, 18, 22, 26, 30). Er steigt steiler als im
   Wellenkampf, weil hier weder Tempo noch Anzahl der Monster nennenswert wachsen: Der
   Schaden trägt die Schwierigkeit der späten Wellen allein. Mit der Frage hat er nichts zu
   tun, `t - c` bleibt deren einziges Maß.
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
   `max_health` aus `SkillBook.bonuses()` plus `FortressTier.health_bonus`.
   Die Kopfleiste ist die des Kampfs (`hud.tscn`). Den Stand von Leben und Rüstung führt nur
   `GameState`, der Wehrgang hat keinen eigenen.
10. **Lernziele.** Ein Thema kann die Lernziele seines Lehrplans führen (`objectives` mit
   Stufe und Überschrift, `source` mit Fassung), jeder Begriff nennt dann eines davon
   (`objective`). Die Tabelle enthält alle, auch die ohne Begriff, damit sich Abdeckung
   rechnen lässt. Die Fassung steht in der Id (`ctfl4:…`), eine neue Lehrplanfassung
   bekommt eigene Ids. Das Lernziel steht nur auf der Auflösungskarte und in der Statistik,
   nie während der Frage: Es verriete das Thema. Die K-Stufe gehört zum Lernziel und ist kein
   Maß der Frage. Den Text baut nur `TermQuiz.objective_line`.
11. **Fähigkeiten.** Bollwerk und Genesung wirken wie im Wellenkampf, über dieselben
   Methoden in `GameState`: Die Rüstung ist zu Beginn voll, fängt den Bolzen vor dem Leben ab
   (`damage_fortress`) und kommt je Welle um die Instandsetzung zurück (`regen_armor`). Ein
   Treffer im ersten Versuch heilt (`heal_for_correct`), auch ohne Fähigkeit um den Grundwert;
   ein späterer Versuch heilt nicht, sonst wäre Raten umsonst. Der Explosionspfeil ist reine
   Optik: Der Pfeil glüht, das getroffene Monster vergeht im Feuerball, die Nachbarn in
   `BLAST_FLINCH_RADIUS` zucken nur. Jedes Monster trägt eine Frage, keines darf ohne Antwort
   fallen. Wachkatapult, Zauberplätze, Zeitwandler und die übrigen Späher-Knoten wirken nicht.
12. **Eine Sitzung wie der Wellenkampf.** Ein Lauf mit mindestens einer Antwort zählt für
   Serie, Spieltage, Antworten und Genauigkeit, auch nach einem Abbruch; gezählt wird der erste
   Versuch je Monster. Die Sitzung trägt `kind: "rampart"`, ohne das Feld ist es ein
   Wellenkampf. Rekorde kommen nur aus Wellenkämpfen, und die Genauigkeit vergleicht nur
   Sitzungen derselben Art: Vier Karten sind leichter als Tippen.
   Der EventBus hat dafür eigene Signale (`rampart_started`, `rampart_answered`,
   `rampart_wave_ended`, `rampart_ended`). Die des Wellenkampfs sendet der Wehrgang nicht, denn
   daran hängen Plaketten, Kampf-Erfolge und die Zähler des Kampfs.

## Folgen

- Plaketten und die Feier beim Meistern gibt es im Wehrgang wie im Wellenkampf (ADR 0040,
  Nachtrag „Buchen und Feiern“). Sitzt ein Begriff in allen Aufgaben, sendet der EventBus
  `term_mastered`, das Gegenstück zu `lexeme_mastered`. Seine Kampfzeit steht je Welle in `battles`, nicht an der Sitzung.
- Die Spur kennt `rampart_start`, `rampart_answer`, `rampart_wave` und `rampart_end`;
  `TraceSanitizer` lässt deren Zahlen und Aufgaben-Ids durch. `rampart_answer` trägt
  daheim auch die gezeigten Texte (`prompt`, `cards`) und die Indizes `pick` und `right`,
  zur Auswertung der falschen Karten; sie gehen nicht hinaus.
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
- Der Spieler steht fest auf der Zinne, ohne Sturmangriff und Schusstempo der Ich-Sicht. Ziehen mit der Maus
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
