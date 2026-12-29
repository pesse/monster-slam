# ADR 0040 — Ein Gerüst für alle Kampfformen

Status: **angenommen** · Datum: 2026-12-17 · Ändert ADR 0035 (Punkte 4, 5, 7, 12) und
ADR 0020 („Bewusst nicht“ gilt nur noch für Expertenmodus, Testvorbereitung und Boss)

## Kontext

Es gibt zwei Kampfformen mit Wellen: den Wellenkampf (`WaveRunner`, `battle.tscn`) und den
Wehrgang (`RampartFight`, `rampart_fight.tscn`, ADR 0035). Weitere sollen folgen. Beide
Formen haben denselben Ablauf: Start hinter dem Schleier, Wellen, Wellengrenze mit
Speichern, Auflösung und Abschluss, Pause, Verlassen und Lauf-Ende. Jede Form setzt diesen
Ablauf aber selbst um. Gemeinsam sind nur die Bausteine (`SceneZoom`, `BattleClock`,
`LeakReveal`, `ChestReward`, `SaveCoordinator`, `GameState`), und jede Form verdrahtet sie
auf ihre Weise. Die Folgen:

- **Der Ablauf weicht ab.** Den Wehrgang kann man nicht pausieren und nicht rasten. Sein
  Wellenabschluss ist ein eigenes Panel, das Kiste und Erfahrung aus `wave_stats.gd`
  nachbaut. Die Einstellungen (ADR 0039) sitzen in jedem Kampf an einer anderen Stelle:
  in der Pause, in der Kopfleiste, neben der Frage.
- **Querschnittsdienste vergessen eine Form.** Die Musik erkennt Kämpfe an einer Liste von
  Szenenpfaden (`Music.BATTLE_SCENES`), und der Wehrgang fehlte darin anfangs. Der Wehrgang
  sendet eigene Signale (ADR 0035, Punkt 12). Deshalb muss jeder Hörer beide Signalsätze
  kennen, und `StatsUploader` und `FreezeWatch` kennen nur den des Wellenkampfs.
- **Eine neue Form fängt bei null an** und erbt die Lücken der letzten.

Die eigenen Signale sollten verhindern, dass Erfolge und Rekorde des Wellenkampfs im Wehrgang
gelten. Das Ziel bleibt richtig, der Weg nicht: Er trennt die Ereignisse, obwohl nur einzelne
Regeln verschieden sind.

## Entscheidung

1. **Ein Gerüst, mehrere Formen.** Es gibt genau eine Kampfszene (`scenes/battle/fight.tscn`,
   Skript `Fight`). Sie führt den Ablauf eines Laufs. Die Form ist ein Kind darin und führt
   ihre Wellen. Welche Form spielt, entscheidet `RunRequest` aus der Art des Levels, und
   die Karte startet immer `fight.tscn`.

   | Das Gerüst (`Fight`) | Die Form |
   |---|---|
   | Laufanfrage, `SaveCoordinator.hold`, `GameState.reset` und `apply_skills` mit dem Bonus der Festungsstufe | die Festungsstufe (Wörter: `FortressTier.run_tier`, Begriffe: `term_group`) |
   | Vorwärmen hinter dem Schleier (`FxWarmup`), Einzoomen, Auszoomen | ihre Bühne und was sie vorwärmen muss |
   | Kampfuhr, Pause (`PauseOverlay`), Einstellungen, Esc mit Rückfrage „Rasten?“ | ihre Eingabe (Tippen, Karten wählen) |
   | Wellengrenze: Commit (ADR 0024), Festungsausbau, Auflösung (`LeakReveal`), Abschluss (`WaveStats`), die Wellensignale | eine Welle: Monster, Fragen, Wertung, wann sie zu Ende ist, ihr Ergebnis |
   | Lauf: Start, Rasten, Fortsetzen, Ende, die Lauf-Signale | den Zustand einer angefangenen Welle für den Speicherstand, und wann der Lauf vorbei ist |

2. **Ein schmales Protokoll, die Form meldet nach oben.** Das Gerüst ruft die Form nur für
   wenige Dinge auf: eine Welle beginnen (`start_wave(nummer, übertrag)`), die Eingabe sperren
   und freigeben (Pause, Dialoge, Einstellungen) und einen Schnappschuss zum Rasten holen.
   Alles andere meldet die Form mit Signalen an das Gerüst: `wave_finished(ergebnis)` und
   `fortress_fell`. Das Gerüst ruft keine Folge von Hooks auf, deren Reihenfolge die Form
   kennen müsste.

   Der Vertrag ist eine Basisklasse `FightForm` ohne Zustand und ohne Logik. GDScript hat
   keine Interfaces, und das heutige Duck-Typing (`has_signal(…)`) bricht still. Geteilte
   Logik kommt nicht in diese Klasse, und Formen erben nicht voneinander.

3. **Plätze statt Fähigkeits-Flags.** Was eine Form zusätzlich zeigt, bringt sie selbst mit
   und hängt es in einen Platz des Gerüsts: Extras der Kopfleiste, die Wahl vor der nächsten
   Welle im Abschluss (beim Wellenkampf die Schwierigkeit), die Leiste über der Eingabe
   (Zauber, Schnell auflösen, Ich-Sicht). Ein leerer Platz bleibt leer. Weder das Gerüst noch
   `WaveStats` fragen, was eine Form kann.

4. **Die Beschreibung einer Form.** Jede Form trägt `kind` (`"waves"`, `"rampart"`) und
   inhaltliche Merkmale. Das erste ist `answer_mode`: `"typed"` (getippt, unter Zeitdruck)
   oder `"choice"` (aus Karten gewählt). Es gilt:
   - **Ob etwas zählt, entscheidet ein Merkmal, nie `kind`.** „Unberührt“ und „Am seidenen
     Faden“ gelten nur bei `answer_mode = "typed"`. Für `"choice"` gibt es später eigene
     Erfolge, auch für Wellen ohne Fehler. Sie sind weniger wert, deshalb sind es andere.
     Eine künftige Form mit Tippen auf dem Wehrgang zählt damit von selbst mit, ohne dass
     jemand die Erfolge anfasst.
   - **`kind` dient zum Gruppieren und Protokollieren:** Sitzung, Spur, Statistik je Form,
     Rekorde je Form, Genauigkeit nur zwischen Sitzungen derselben Form (ADR 0035, Punkt 12).
   - Ein neues Merkmal kommt dazu, wenn eine Regel eines braucht. Es benennt die Eigenschaft
     (wie geantwortet wird), nicht die Form.

5. **Ein Satz Lauf- und Wellensignale für alle Formen.** Das Gerüst sendet `run_started`,
   `run_ended`, `run_suspended`, `run_resumed`, `wave_started` und `wave_cleared`, für jede
   Form. Sie tragen die Beschreibung der Form, und `wave_cleared` trägt das Ergebnis der Welle
   als Tatsachen: gewonnen, Leben danach, ob die Festung Schaden nahm, richtig, falsch.
   Hörer entscheiden aus Tatsachen und Merkmalen. `rampart_started`, `rampart_wave_ended`
   und `rampart_ended` fallen weg.
   Was nur eine Form betrifft, bleibt ihr Signal: die Antwort (`answer_judged`,
   `rampart_answered`, die Wertung „nur der erste Versuch“ gehört zur Form) und die
   Plaketten aus der Restzeit eines Monsters.

   Die Spur behält ihre Zeilennamen: `TraceLog` schreibt bei `kind = "rampart"` weiter
   `rampart_start`, `rampart_wave` und `rampart_end`, damit Auswertungen älterer Spuren
   gültig bleiben. Die Sitzung behält `kind: "rampart"`, ohne das Feld ist es wie bisher ein
   Wellenkampf.

6. **Musik und Querschnittsdienste hören auf den Lauf, nicht auf Szenen.** `Music` wählt den
   Kampfbereich mit `run_started`. Die Pfadliste `BATTLE_SCENES` fällt weg. `StatsUploader`
   und `FreezeWatch` hören auf die Lauf-Signale und erfassen damit jede Form. Ein Dienst, der
   eine Form auslässt, ist ein Fehler, keine Abweichung, die man einträgt.

7. **Der Wehrgang rastet und setzt fort** wie der Wellenkampf (ADR 0020 samt Nachträgen):
   „Rasten“ auf Stufe 2 des Abschlusses, „Rasten?“ mit Esc mitten in der Welle,
   „Fortsetzen“ und das ✕ auf der Gebietskarte, das Lagerfeuer auf der Buchkarte.
   - **Ein Platz je Unit und Form.** Der Schlüssel in `<profil>_runs.json` ist
     `<book>/<unit>` für den Wellenkampf, wie bisher, und `<book>/<unit>/rampart` für den
     Wehrgang. So verdrängt ein Wehrgang keinen langen Wellenlauf derselben Unit. Ältere
     Dateien lesen sich unverändert.
   - **Gespeichert wird, was im Wellenkampf gespeichert wird** (ADR 0020), kein Feld mehr.
     Für eine angefangene Welle steht, was sie schon hinter sich hat: richtig, falsch, Punkte,
     Erfahrung, gespielte Fragen. Die übrigen Monster kommen als neue wieder, mit neu
     gezogenen Fragen.
   - **Auswahl.** Die Gebietskarte markiert nach einem Kampf, was er gespielt hat. Ein
     Wehrgang verdrängt diese Markierung nicht mehr durch den gerasteten Wellenlauf (heute
     bevorzugt `AreaMap._initial_selection` den Rastplatz).

8. **Der Wehrgang läuft wie der Wellenkampf, bis die Mauer fällt oder der Spieler rastet.**
   Er ist eine Kampfform, keine Vorbereitung auf eine Arbeit. Die Grenzen aus ADR 0035,
   Punkt 5, fallen weg: Der Lauf endet weder, wenn jede Frage einmal dran war, noch nach
   `MAX_WAVES` Wellen.
   - **Auswahl des Wellenkampfs, keine eigene:** die Reihenfolge ist
     `WaveGenerator.ordered` (ADR 0018, Punkt 3: Bedarf × Dringlichkeit, Anteil der neuen),
     die Fälligkeit gilt wie dort. Der Wehrgang nimmt daraus nur je Begriff die erste Frage
     (`TermQuiz.pick_wave`): ohne Zurücklegen innerhalb einer Welle, nie zwei Fragen zu
     demselben Begriff (bleibt); über den Lauf hinweg kommt wieder, was fällig ist.
   - **Der Schaden steigt mit jeder Welle weiter, ohne Deckel:** Wer sicher ist, verliert
     dadurch nichts. Die Kurve bleibt die des Wehrgangs (`MISS_DAMAGE` und
     `MISS_DAMAGE_PER_WAVE`, ADR 0035, Punkt 6), steiler als im Wellenkampf. Das Tempo wächst hier
     nicht, und die Zahl der Monster nur bis zu den sieben Plätzen der Bühne.
   - `t - c` bleibt das einzige Maß der Frage (ADR 0035, Punkt 6).

9. **Ein Wellenabschluss für alle Formen.** `WaveStats` ist der Abschluss jeder Form, mit
   Stufe 1 (Ergebnis, Kiste, Erfahrung) und Stufe 2 (Sitzungsbilanz, nächste Welle, Laden,
   Rasten). Er liest das Ergebnis der Welle (Punkt 5), und was eine Form dazu zeigt, steht in
   ihrem Platz (Punkt 3). Verbesserungen am Abschluss gelten für alle Formen. Das Panel
   `WaveEnd` des Wehrgangs fällt weg. Den Zauberladen zeigt nur eine Form, in der Zauber wirken;
   der Wehrgang blendet ihn aus (`presentation().stats.shop`).

10. **Der Boss bleibt eine eigene Szene.** Er hat keine Wellen und keinen Lauf. Pause,
   Einstellungen und Verlassen nimmt er aus denselben Teilen wie das Gerüst, nicht aus eigener
   Nachbildung. Ob er später eine Form wird, entscheidet ein eigenes ADR. Während der Boss
   urteilt, sind Pause und Einstellungen gesperrt, Esc nicht: Das Urteil kann auf einen
   langsamen Dienst warten (ADR 0025), und der soll niemanden im Kampf festhalten. Im Gerüst
   sperrt „Schnell auflösen“ dagegen auch Esc, weil es in Sekunden vorbei ist.

## Bewusst nicht

- **Keine Basisklasse mit Ablauf, von der die Kämpfe erben.** Der Wellenkampf ist ein
  `Node3D`, der Wehrgang ein `Control`, und ihre Bühnen haben nichts gemeinsam. Eine Klasse
  mit Ablauf und Bühne würde zur Sammelstelle für „wenn Wehrgang, dann …“. Das Gerüst besitzt
  den Ablauf, die Form ist ein Teil darin (Punkt 2).
- **Noch keine Zerlegung der Form in Rollen.** Bühne, Fragenquelle, Eingabe und Wertung
  könnten eigene Teile werden, die sich kombinieren lassen. Bei zwei Formen wären die Achsen
  geraten, und im Wellenkampf sind Bühne und Eingabe eng verflochten (Zeitlupe beim Tippen,
  Standbild, Ich-Sicht). Zerlegt wird, wenn eine dritte Form zeigt, welche Achse wirklich
  variiert. Bis dahin erbt keine Form von einer anderen. Wer das will, zerlegt stattdessen.
- **Keine Strategy für die Regeln der Verbraucher.** Ein Regelobjekt der Form („zählt für
  Erfolge?“, „zählt für Rekorde?“) müsste jeden Verbraucher kennen, und `battle` hinge an
  `progression`. Seine Methoden wären meist feste Ja/Nein-Antworten. Die Verbraucher
  entscheiden selbst, aus Tatsachen und Merkmalen (Punkt 4, 5).
- **Keine gemeinsamen Antwort-Signale.** Was eine Antwort ist und was sie zählt, gehört zur
  Form (Punkt 5).

## Folgen

- Eine neue Kampfform ist eine `FightForm` mit eigener Bühne, ihren Platz-Beiträgen, einem
  `kind` und ihren Merkmalen, dazu ein Eintrag in `RunRequest`. Pause, Rasten, Abschluss,
  Musik, Statistik, Sitzung und Spur kommen vom Gerüst. Neu prüfen muss man nur die Regeln,
  die nach einem Merkmal fragen, dessen Wert die Form neu einführt.
- `WaveRunner` wird zur Form `WaveForm`. Was nur das Tippen betrifft, bleibt dort: Zeitlupe,
  Standbild, Zauber, Mini-Boss, Ich-Sicht, Schnell auflösen. Die Tests, die heute
  `battle.tscn` laden, laden `fight.tscn` mit einem Wellenkampf-Level.
- `AchievementBook` prüft „Unberührt“ und „Am seidenen Faden“ nur bei
  `answer_mode = "typed"`. `SessionLog`, `TraceLog` und `AchievementBook` hören nur noch auf
  die Lauf- und Wellensignale.
- Handbuch: Pause, Rasten und das Lauf-Ende im Kapitel zum Wehrgang. Der Speicherstand
  bekommt keine neuen Felder, `RunSave.FORMAT` bleibt 1.
- `docs/ARCHITECTURE.md` bekommt einen Abschnitt „Kampfgerüst und Formen“, der Abschnitt
  zum Wehrgang verweist darauf.

## Reihenfolge

Jeder Schritt ist für sich spielbar und wird einzeln committet.

1. Die Beschreibung der Form (`kind`, `answer_mode`) und die gemeinsamen Lauf- und
   Wellensignale, auch im Wehrgang; Hörer umstellen, Erfolge auf `answer_mode` (Punkt 4–6).
   Damit sind die Lücken bei Statistik und `FreezeWatch` geschlossen, ohne Umbau der Szenen.
2. Musik über `run_started` statt Szenenpfaden.
3. `Fight` und `FightForm` mit dem Wehrgang als erster Form: Start, Pause, Einstellungen,
   Verlassen, `WaveStats` als Abschluss (Punkt 1–3, 9).
4. Rasten und Fortsetzen im Wehrgang, Lauf ohne Grenzen (Punkt 7, 8).
5. Der Wellenkampf zieht als `WaveForm` ins Gerüst.
6. Der Boss nimmt Pause, Einstellungen und Verlassen aus dem Gerüst (Punkt 10).

## Nachtrag: Buchen und Feiern (2026-12-24)

Die Feier beim Meistern und die Plaketten hingen am Wellenkampf. Der Wehrgang verwarf, was
`PlayerProgress.record` meldet, und im Wellenkampf stand derselbe Ablauf an drei Stellen.
Wer nur Begriffe übt, erfuhr nie, dass eine Aufgabe sitzt.

- **`AnswerLedger` bucht für alle Formen:** Lernstand, `item_reviewed`, `task_mastered`,
  `lexeme_mastered` oder `term_mastered`, Plaketten. Das Gerüst legt es an und gibt es der
  Form; eine Form ruft `PlayerProgress.record` nicht selbst.
- **Die Feier gehört dem Gerüst** (`fight.tscn`), samt Pause des Baums, Vorwärmen und der
  Sperre von Pause und Esc. Wann gefeiert wird, sagt die Form: der Wehrgang nach dem
  Einschlag (`AnswerLedger.settle`), die Welle endet erst danach.
- **Was als Antwort zählt, bleibt bei der Form** (Punkt 5): im Wehrgang nur der erste
  Versuch. `rampart_answered` bleibt für die Spur; die Sitzung zählt `item_reviewed`.
- **„In letzter Sekunde“** braucht eine Restzeit und kommt im Wehrgang nicht vor. Die
  Erfolge aus Punkt 4 („Unberührt“, „Am seidenen Faden“) gelten weiter nur beim Tippen.

## Nachtrag: Rückfall und Feier (2026-12-29)

Gefeiert wurde nur, was `mastered_at` zum ersten Mal setzte. War die letzte offene Aufgabe
eines Begriffs schon einmal gemeistert und zurückgefallen, wurde er ohne Meldung komplett;
auf der Karte zählte er plötzlich mit.

- **`AnswerLedger` meldet jeden Übergang über die Schwelle:** `task_mastered` beim ersten Mal,
  sonst `task_regained` („Aufgabe sitzt wieder!“). `mastered_at` bleibt das Datum der ersten.
- **Wort und Begriff feiern bei jedem Komplettwerden** mit demselben Text: ob sie schon einmal
  komplett waren, ist nicht gespeichert.
- **Mehrere in einem Frame** (Lückentext) feiern alle, nicht nur eines.
