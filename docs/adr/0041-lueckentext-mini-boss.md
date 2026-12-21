# ADR 0041 — Lückentext-Mini-Boss: die Zeit steht, bis abgegeben ist

Status: **Angenommen** · Datum: 2026-12-20 · ergänzt ADR 0034 · baut auf ADR 0008, 0010, 0018, 0020, 0040

## Kontext

Der Mini-Boss (ADR 0034) bündelt die Formen eines Worts. Was er nicht zeigt: wie Wörter und
Formen in einem Zusammenhang stehen. Genau das fragt der Unterricht oft ab, als Lückentext
(„Setze die Verben in der richtigen Zeitform ein“). Im Wellenkampf hat jedes Monster seine
eigene Frage, und es gibt keinen Ort für mehrere Lücken auf einmal.

Ein Lückentext liest sich nicht unter Zeitdruck. Wer zuerst lesen muss, worum es geht,
verliert sonst gegen das Tempo statt gegen die Sprache. Deshalb steht die Zeit, solange er
offen ist.

Lücken aus den vorhandenen Daten abzuleiten, reicht nicht:
- Die Buchsätze der dritten Spalte (ADR 0026) ergeben mit „~“ als Lücke in rund einem Drittel
  der Fälle einen falschen Satz, viele haben gar kein „~“.
- Die Boss-Sätze (ADR 0004) gibt es nur für wenige Units. Ihr Schlüssel (`must_contain`)
  steht in einer von mehreren gültigen Übersetzungen. Als feste Lücke in einem festen Satz
  fehlen dazu die Alternativen, die in diesem Satz gelten.
- Einzelne Sätze sind kein Text: der Zusammenhang ist der Grund für die Form.

## Entscheidung

1. **Wann.** Jede fünfte Welle (`MiniBoss.EVERY`) gehört einem Mini-Boss allein, ohne
   gewöhnliche Monster (ADR 0034, Punkt 1 in der geänderten Fassung). Seine Art ist zufällig,
   aber nie dieselbe wie beim letzten Mini-Boss des Laufs (`ClozeBoss.pick_kind`): Formen
   (ADR 0034) oder Lückentext. Gibt der Bereich nur eine Art her, kommt sie auch zweimal
   nacheinander; gibt er keine her, bleibt die Welle eine gewöhnliche. Eine fortgesetzte
   Welle bringt ihren Mini-Boss wieder, solange er nicht besiegt war (ADR 0034, Punkt 5).

2. **Eigene Inhalte.** Kategorie `cloze` im Submodule, `cloze/<sprache>_<band>_unit<n>.json`,
   erzeugt nach einer nicht öffentlichen Generierungsvorgabe. Begonnen wird mit Green Line
   (Units 1 und 2, je Teil ein Text).

   ```json
   {
     "id": "cloze.en.gl.u9.p1.zoo",
     "book": "greenline", "unit": 9, "part": 1,
     "text": "Last Sunday Tom {0} to the zoo. He {1} a big lion …",
     "gaps": [
       { "lexeme_id": "lex.en.gl.go", "form": "past_simple", "hint": "go",
         "answer": "went", "accepted": ["went"] },
       { "lexeme_id": "lex.en.gl.lion", "hint": "Löwe",
         "answer": "lion", "accepted": ["lion"] }
     ],
     "grammar_tags": ["past_simple"]
   }
   ```

   - **Vier bis sechs Lücken** (`ClozeBoss.MIN_GAPS`, `MAX_GAPS`), jede genau einmal im Text,
     der Text höchstens ~60 Wörter, damit die Tafel bei 1152×648 unter dem Golem passt.
   - **Der Hinweis** (`hint`) ist bei einer Form die Grundform (`go`), sonst das deutsche
     Wort (`Löwe`). Er steht grau im leeren Feld und verschwindet mit dem ersten Buchstaben;
     daneben in Klammern kostete er eine Zeile je Lücke.
   - **„Gesucht“** unter dem Titel nennt die Zeiten der Formlücken aus `grammar_tags`
     (`ClozeBoss.wanted`, „Verben im Simple Past und Wörter auf Englisch“). Ohne sie war
     bei der Grundform offen, welche Form gemeint ist. Zeiten ohne Regel in `GrammarRules`
     (Französisch) nennt sie aus der Form der Lücke (`ClozeBoss.FORM_LABELS`), die Sprache
     der Wörter aus der Lexem-Id.
   - `answer` ist die Form, die das Buch erwartet; `accepted` alles, was in genau diesem Satz
     gilt.
   - `grammar_tags` nur aus `GrammarRules.RULES`.
   - Kategorie an den vier Stellen (ADR 0003) und in `packs.yaml`; `min_app_version` von
     `language-greenline` auf 0.58.0, erst diese App kennt die Kategorie.

3. **Welcher Text.** Jede Lücke zeigt auf eine vorhandene Aufgabe: mit `form` auf die
   Formaufgabe (`definition.requires_form`), sonst auf die Übersetzung aus dem Deutschen.
   **Gebeugte Form ohne Formaufgabe** (Nachtrag 2026-12-21): Im Französischen haben nur
   unregelmäßige, reflexive und *être*-Verben Formen (ADR 0008, Punkt 7), Passé composé und
   Conditionnel nur mit *je*. Damit Lückentexte trotzdem Verben in Zeiten abfragen, darf eine
   Lücke ohne `form` eine gebeugte Form verlangen (*j'ai {0}* → „caché“) und trägt dann
   `tense` mit dem Formtyp der Zeit (`fr_passe_compose`, `fr_pres_3sg` …). Der Hinweis ist das
   deutsche Wort, die Lücke zählt für die Übersetzung, und „Gesucht“ nennt die Zeit. Der Satz
   muss die Form eindeutig festlegen (Subjekt oder Hilfsverb im Text).
   Infrage kommen nur Texte, deren Lücken alle in `WaveGenerator.listing()` des Laufs stehen,
   damit auch nur Texte aus dem Bereich des Laufs. Unter ihnen der, dessen Lücken dort im
   Schnitt zuerst kommen, also nach demselben Bedarf wie jeder Spawn (ADR 0018). Gezeigt wird
   zuerst der Text, den das Profil am längsten nicht gesehen hat (nie gesehen zuerst), bei
   Gleichstand der nach Bedarf (`ClozeBoss.choose`). Den letzten Auftritt je Text merkt sich
   `ClozeHistory` in der Profildatei `_cloze`, über Läufe und Tage hinweg: wer tagelang
   denselben Teil spielt, sieht sonst immer den Text mit dem größten Bedarf.

4. **Der Golem.** Monster `monster.mini_boss_cloze`, Rig „Large“ (`rig: "large"`, eigene
   Animationen `Rig_Large_*`). Bis das Modell aus KayKit Skeletons (Extra) gekauft ist, steht
   `Mannequin_Large` aus den Character Animations dafür; der Tausch ist nur ein anderer `model`
   im Monster-Eintrag.
   - **Ankündigung** wie ADR 0034, Punkt 6: Band, Grollen, Zeichen am Spawnpunkt, nach
     `ANNOUNCE_LEAD` kommt er hervor.
   - **Er ist kein Ziel.** Er steht nicht in `_active`: keine Antwort, kein Zauber, kein Pfeil,
     kein Katapult trifft ihn, und er schreibt keine Spawn-Zeile. Er zählt nicht zum Soll der
     Welle; das tun seine Lücken.
   - **Er rennt nur ein Stück** (`ClozeBoss.RUN_DISTANCE` vom Spawn, `RUN_SPEED`, `Running_A`),
     bleibt mit einem Stampfen stehen und zeigt nach `STAND_BEFORE_PANEL` die Tafel. So bleibt
     er im Iso-Bild über der Tafel, und sie darf fast den ganzen unteren Bildteil nehmen.
     Keine Kamerafahrt: sie zöge ihn hinter die Tafel.
   - **Ohne Stocken.** Sein Modell ist groß; es erst beim Auftritt aufzubauen und zu zeichnen
     ließ das Bild stocken. Er wird zum Wellenbeginn gebaut, still und ohne Schild unter dem
     Boden, wo die Kamera ihn einmal zeichnet (`_prebuild_golem`); die Tafel baut sich beim
     Auftritt versteckt auf (`ClozePanel.prepare`). Die Explosion seines Auftritts hat kein
     Licht: es neben dem großen Modell verlöschen zu lassen, stockte ebenso. Das gilt auch für
     den Formen-Boss.

5. **Die Zeit steht** über die Baum-Pause, wie Feier und Standbild (ADR 0010), nicht über
   `Engine.time_scale`, das gehört `SlowMotion`. Die Tafel (`ClozePanel`) läuft mit
   `process_mode = ALWAYS`. Die Eingabe der Welle wird geschlossen. Beim Schließen der Tafel
   verschiebt sich `spawned_at_ms` jedes Monsters um die tatsächliche Dauer (anders als bei
   der Feier ist sie vorher unbekannt). Ein Monster, das in der Pause des Feldes zum Golem
   aufschließt, gibt es nicht: die Welle gehört ihm allein (Punkt 1).
   - **Aussehen: Pergamentrolle** (`assets/ui/cloze/`, Variante 1 der Entwürfe in
     `assets/ui/bosses/sources/cloze-mockups/`). Pergament als Nine-Slice (`ClozeScroll`),
     darüber die Rolle oben und gespiegelt unten, Tinte statt Sprechblasentext
     (`ClozeText`, `ClozeTitle`, `ClozeAccent`, `ClozeHint`). Die Rollen hängen an einem
     `Node2D` in der Karte, weil ein Container sie nicht über seinen Rand ließe. Die Tafel ist
     1100 px breit und liegt vor dem HUD, weil sie sonst unter Zauberplätzen und Legende läge.

6. **Eingabe, nur mit der Tastatur.**
   - Die erste Lücke ist aktiv. Enter springt zur nächsten, Tab und Shift+Tab gehen wie überall
     durch die Felder. Enter in der letzten Lücke gibt ab, daneben ein Knopf „Abgeben“.
   - Sind Lücken leer, fragt ein `ConfirmDialog`; der Fokus steht auf „Weiter ausfüllen“.
   - **Alle Lücken sind gleich breit** (die längste `answer` oder der längste `hint` des
     Texts), damit die Breite die Lösung nicht verrät.
   - Ziffern, V und F sind Buchstaben, keine Zauber und keine Ansicht. Pause und Einstellungen
     sind zu (`is_busy`), ein bares P ist ein Buchstabe. **Esc** fragt wie überall „Rasten?“
     (ADR 0040), die Tafel sperrt dabei ihre Eingabe.

7. **Wertung.** Jede Lücke für sich mit `AnswerEvaluator` gegen `accepted`, mit derselben
   Nachsicht wie im Wellenkampf (ADR 0008). Keine Nähe, kein Modell. Leer ist falsch.

8. **Auflösung.** Nach der Abgabe bleibt die Tafel stehen (die Zeit auch) und zeigt in jeder
   Lücke die Buchform im gefärbten Feld: richtig grün mit ✓, nachsichtig dazu mit den Marken des Standbilds
   (ADR 0010, Punkt 2), falsch oder leer rot mit ✕. Die getippte Form erscheint nicht
   (ADR 0010, Punkt 2). Darunter „n von m richtig“. Enter oder „Weiter“ schließt sie.

9. **Ein Maß, gebucht beim Schließen.** Jede Lücke bekommt zu Wellenbeginn den Plan ihrer
   Aufgabe (`WaveGenerator.plan`), mit Punkten, Erfahrung und Schaden aus `t − c` wie jeder
   Spawn. Beim Schließen der Auflösung zählt jede richtige Lücke wie ein besiegtes Monster,
   jede falsche oder leere wie ein durchgelassenes: ihr Schaden an der Festung, ein Schlag
   mit Explosion an der Mauer. Fällt die Festung, endet die Welle verloren. Danach zerplatzt
   der Golem.

10. **Lernstand.** Jede Lücke zählt für ihre Aufgabe, richtig wie falsch, ohne Antwortzeit
    (`response_time_ms = 0`; `PlayerProgress.record` speichert die Zeit nur). Eine neue
    Meisterung feiert nach dem Schließen. Der Lückentext bekommt kein eigenes Learnable.

11. **Rasten und Zeitraffer.** Wer auf der Tafel rastet, bucht nichts: die Lücken bleiben
    offen, und die fortgesetzte Welle bringt den Golem mit demselben Text wieder (ADR 0034,
    Punkt 5). Passt der Text nicht mehr in den Pool, kommt ein anderer; passt keiner, kommen
    die Lücken als gewöhnliche Monster. Besiegt ist der Golem, sobald der Text gebucht ist. Im
    Zeitraffer gibt es keine Tafel, alle Lücken zählen leer, wie jedes Monster, das dort
    durchläuft.

12. **Spur.** Signal `EventBus.cloze_submitted(cloze_id, gaps, typed, duration_ms)`;
    `TraceLog` schreibt eine Zeile `cloze` mit Text-Id, je Lücke Aufgabe, richtig und
    nachsichtig, das Getippte und die Dauer der Tafel. `TraceSanitizer` lässt Text-Id, Lücken
    und Dauer hinaus, nichts Getipptes.

13. **Kampfzeit.** `BattleClock` zählt den angehaltenen Baum nicht, also auch die Tafel nicht;
    die Dauer steht in der Spur.

## Bewusst nicht

- **Kein Zeitdruck in der Tafel**, auch kein sanfter. Das ist der Kern der Idee.
- **Keine Wortbank** zur Auswahl. Getippt wird, wie im ganzen Wellenkampf.
- **Keine Lücken aus Buch- oder Boss-Sätzen** (siehe Kontext).
- **Kein Urteil über den ganzen Text** und keine Erklärung durch ein Modell.
- **Keine eigene Aufgabendefinition** für den Lückentext: eine Lücke ist die Aufgabe, auf die
  sie zeigt, mit deren Schwierigkeit und Lernstand.

## Folgen

- Neu: `ClozeBoss` (Art, Auswahl, Wertung; statisch und getestet), `ClozePanel` mit Vorlagen
  `cloze_word.tscn` und `cloze_gap.tscn`, Theme-Typen `ClozeFlow`, `ClozeGap`, `ClozeRight`,
  `ClozeWrong`, `Monster.stand()` und `MINI_CLOZE`, `RigAnimations.general_of`/`movement_of`.
- Werkbank: `--fight --cloze` zeigt Anmarsch, Tafel, Rückfrage und Auflösung.
- Die Lückentexte gibt es zuerst für Green Line 1 und 2. In einem Bereich ohne Texte kommt
  immer der Formen-Boss.
- Wird das Golem-Modell gekauft: Datei nach `assets/models/monsters/`, `model` im Eintrag
  `monster.mini_boss_cloze` umstellen, CREDITS ergänzen.

## Nachtrag 2026-12-21: Lückentext im Wehrgang

Der Wehrgang (ADR 0035) fragt jeden Fachbegriff für sich. Die Prüfung fragt aber auch, wie
Begriffe zusammenhängen (Fehlhandlung, Fehlerzustand, Fehlerwirkung; die Testaktivitäten in
ihrer Folge). Ein Text mit Lücken fragt genau das, und der Wehrgang hat Wellen wie der
Wellenkampf.

1. **Wann.** Auch im Wehrgang gehört jede fünfte Welle (`MiniBoss.EVERY`) dem Golem allein.
   Einen Formen-Boss gibt es dort nicht: Passt kein Text, bleibt die Welle eine gewöhnliche.
   Eine fortgesetzte Welle bringt ihn wieder, solange sein Text nicht gebucht war (Punkt 8).
2. **Lücke mit Begriff.** Eine Lücke trägt `term_id` statt `lexeme_id` und `form` und zählt für
   `term:def_to_term:<id>` (Beschreibung → Begriff): Der Text beschreibt, die Lücke nennt.
   Infrage kommen nur Texte, deren Lücken alle im Pool des Laufs stehen, also in den
   gewählten Themen; gewählt wird wie in Punkt 3. `hint` darf fehlen, „Gesucht“ nennt
   „Fachbegriffe“. `accepted` führt die Synonyme des Glossars.

   ```json
   {
     "id": "cloze.istqb.u1.grundlagen.fehlerkette",
     "book": "istqb", "unit": 1, "topic": "topic.istqb.grundlagen",
     "text": "Eine {0} der Entwicklerin führt zu einem {1} im Code …",
     "gaps": [
       { "term_id": "term.istqb.fehlhandlung", "answer": "Fehlhandlung",
         "accepted": ["Fehlhandlung", "Irrtum"] }
     ]
   }
   ```
3. **Getippt**, nicht gewählt: Den Begriff selbst zu nennen ist schwerer als ihn unter vier
   Karten zu erkennen, und genau das soll der Text üben. Gewertet wird wie in Punkt 7.
4. **Ein Maß wie im Wehrgang.** Eine richtige Lücke zählt wie ein Treffer im ersten Versuch:
   Punkte und Erfahrung aus `t − c` mit `TermQuiz.DIFFICULTY` der Richtung, und sie heilt
   (`heal_for_correct`). Eine falsche oder leere zählt wie ein Fehlschuss und kostet die Mauer
   `RampartForm.miss_damage` der Welle. Fällt sie, endet der Lauf. Jede Lücke geht in den
   Lernstand und kommt als Karte (Beschreibung → Begriff) in die Auflösung nach der Welle.
5. **Die Zeit läuft weiter.** Der Wehrgang hat keinen Zeitdruck, den die Tafel anhalten
   müsste; der Baum bleibt frei, die Kampfzeit zählt mit. Pause und Rasten gehen wie in jeder
   Welle, die Tafel sperrt dabei ihre Eingabe.
6. **Tastatur.** Solange die Tafel offen ist, gehören ihr alle Tasten: Tab und die Pfeile
   wechseln keine Monster, ein bares P ist ein Buchstabe (`is_typing`).
7. **Der Golem** steigt hinter dem mittleren Platz aus dem Boden, läuft ein Stück auf die
   Mauer zu, bleibt mit einem Stampfen stehen, und die Tafel geht auf. Nach dem Schließen
   trifft jede falsche Lücke die Mauer, dann zerplatzt er. Modell und Explosion zeigt der
   Wehrgang hinter dem Schleier einmal (`FxWarmup`).
8. **Rasten** auf der Tafel bucht nichts; die fortgesetzte Welle bringt den Golem mit
   demselben Text wieder, wie im Wellenkampf (Punkt 11). Passt keiner mehr, stellt sie so
   viele gewöhnliche Monster, wie der Text Lücken hatte (ADR 0040, Punkt 7).
9. **Spur.** `cloze_submitted` wie im Wellenkampf, dazu je Lücke `rampart_answered` ohne Karten
   (`chosen` -1): Die Sitzung zählt die Lücken als Antworten des Wehrgangs.
10. **Packs.** `cloze/de_istqb_*.json` gehört zu `language-istqb`, dessen `min_app_version`
    auf die App steigt, die Begriffslücken kennt. Die Browser-Fassung nimmt aus `cloze/` nur
    die ISTQB-Texte mit; die der Bücher sind geschützt wie ihre Sätze.
