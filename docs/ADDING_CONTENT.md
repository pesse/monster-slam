# Content erweitern

Für den KI-Agenten und Content-Autoren. Grundregel: **eine JSON-Datei ablegen,
fertig.** Die `ContentRegistry` lädt sie beim nächsten Start (oder `reload()`)
automatisch. Jedes Objekt braucht eine eindeutige `id`.

> **Wo liegt was?** Sprachdaten (`lexemes`, `lexeme_forms`, `lexeme_relations`,
> `sentences`, `sentence_lexemes`, `writing`) liegen unter `data/language/` — ein separates
> **privates** Submodule, weil sie aus urheberrechtlich geschütztem
> Lehrbuchmaterial abgeleitet sind. Spielkonfiguration (Monster, Bosse, Wellen,
> Zauber, Fähigkeitsbäume, Aufgaben-Regeln) liegt direkt unter `data/` im öffentlichen Repo.
> Änderungen an Sprachdaten werden im Submodule committet und gepusht.
>
> **Geschützt oder offen?** Das entscheidet die Quelle, nicht das Fach. Was aus
> Schulbüchern abgeschrieben oder abfotografiert ist, kommt in einen geschützten Pack.
> Was selbst erstellt ist oder aus frei zugänglichen Quellen stammt (z. B. Lehrplan und
> Glossar des ISTQB), kommt in einen offenen Pack.
>
> **Achtung:** eine Datei im Repo ist noch nicht beim Spieler — die verteilte EXE
> enthält keine Sprachdaten. Siehe „Wie kommt neuer Stoff zum Spieler?" unten.

## Sprachdaten & Aufgaben (ERM)

Sprachdaten, Aufgaben-Regeln und Darstellung sind getrennt (siehe `docs/ARCHITECTURE.md`).
Aufgaben werden **nicht mehr pro Wort** angelegt: Es gibt wenige statische
**task_definitions** (Regeln), und der `WaveGenerator` kombiniert sie zur Laufzeit mit
passenden Lexemen. Ein neues Wort abzufragen heißt daher meist nur: **Lexem anlegen** —
für bestehende Aufgabentypen (translate/…) entstehen die Aufgaben automatisch.
Formen und Relationen sind optional und nur für bestimmte Aufgabentypen nötig.

### 1. Lexem → `data/language/lexemes/…json`
Das Wort selbst (Was?).
```json
{ "id": "lex.en.cat", "type": "noun", "lemma_de": "die Katze", "lemma_en": "cat", "tags": ["animals"] }
```
`type`: `noun` | `verb` | `adjective` | `phrase` | `conjunction` | `preposition` | … — die
Wortart. Steuert `allowed_types` der Aufgaben; **nicht** in die `tags` duplizieren.

**Zwei getrennte Auswahl-Achsen** (fürs Session-Setup, siehe `docs/ARCHITECTURE.md`):
- *Themen* über `tags` (z.B. `animals`, `body`, `nature`; Attribute wie `plural`,
  `irregular`, `context`). Leere/keine Tags = keine Themen-Einschränkung.
- *Curriculum* über die Felder `book` (z.B. `"access2"`) + `unit` (int). Damit lässt sich
  „genau diese Unit" üben (Filter schneidet Curriculum UND Themen), und nur so erscheint
  das Wort auf der Landkarte. Einen ungebundenen Grundwortschatz gibt es seit ADR 0006
  nicht mehr — jedes Lexem gehört zu einer Unit.
```json
{ "id": "lex.en.a2.throat", "type": "noun", "book": "access2", "unit": 6, "lemma_de": "der Hals", "lemma_de_alt": ["die Kehle"], "lemma_en": "throat", "tags": ["body"] }
```
Am Lexem gibt es **keine** `difficulty` — wie schwer ein Wort ist, ergibt sich aus dem
Lernstand (`PlayerProgress.confidence`); Aufgaben-Schwierigkeit steht auf der `task_definition`.

**Optionale Felder** am Lexem:
- `cefr` (`A1`…`C2`) und `frequency_band` (`core`/`high`/`common`/`mid`/`low`/`rare`) sind
  deskriptive Metadaten. Sie setzen **keine** `difficulty`, liefern aber einen *Prior* für die
  Start-`confidence` einer noch ungesehenen Aufgabe (`WaveGenerator._confidence_prior`):
  schwerere/seltenere Wörter starten unsicherer → langsameres Monster + mehr Punkte. Fehlen die
  Felder, gilt `PlayerProgress.DEFAULT_CONFIDENCE`.
- `notes`: Freitext für Review/Zweifelsfälle (BE/AE-Hinweis, „warum draft"). Wird vom Spiel
  nicht gelesen, hilft aber bei generierten Sets.
- Unregelmäßige Verben tragen das Feld `irregular: true` (ADR 0009): es macht ihre
  Formaufgaben zur Bedingung für die Meisterung und wird beim Erzeugen gesetzt, in jeder
  Sprache. Der Tag `"irregular"` ist davon getrennt die Achse des Themenfilters (eine
  „unregelmäßige Verben"-Welle); ein Verb mit dem Tag braucht auch das Feld (Datentest).

**Weitere Sprache (Latein, Issue #31, ADR 0007).** Die Sprache steht im Feld `language`;
ohne Feld ist ein Lexem englisch. Die fremde Seite heißt `lemma_<language>` /
`lemma_<language>_alt`, gelesen wird sie nur über `Lexeme.foreign`. Ids und Dateien tragen
die Sprache (`lex.la.<buch>.…`, `la_<buch>_unit<n>.json`), die Buch-Id darf mit keinem
anderen Buch kollidieren.
```json
{ "id": "lex.la.<buch>.amicus", "language": "la", "type": "noun", "book": "<buch>", "unit": 1, "lemma_de": "der Freund", "lemma_la": "amīcus" }
```
Das Lateinbuch zählt 36 kleine Lektionen statt Units: je sechs sind eine Unit
(Lektion 1–6 → Unit 1, 7–12 → Unit 2, …), und die Lektion ist der **Teil** der Unit — als
Feld `part` (1–6) am Lexem, Lektion 10 also `"unit": 2, "part": 4`. Trägt ein Lexem einer
Unit `part`, gilt das Feld für die ganze Unit statt der Viertelung nach Position; die
Gebietskarte hat sechs Teil-Stationen, noch leere stehen gesperrt da.

Makrons dürfen (und sollen, wie im Buch) in den Daten stehen — der `AnswerEvaluator` faltet
sie auf beiden Seiten weg, getippt werden sie nie. Die Formen, die das Buch mitlernen
lässt, stehen als `lexeme_forms` mit `language: "la"`: `la_genitive` und `la_gender`
(`m`/`f`/`n`) am Nomen, `la_present_1sg`, `la_perfect` und `la_ppp` am Verb. Lehrt das
Buch eine Form erst in einer späteren Lektion, trägt die Form diese Lektion als
`unit`/`part` (ADR 0011): die 1. Person der Verben aus Lektion 1–2 `"unit": 1, "part": 3`,
das Perfekt der Verben aus Lektion 1–10 `"unit": 2, "part": 5` (Begleitgrammatik zu
Lektion 11). Eingetragen wird nur, was das Buch bis dahin lehrt: das Perfekt auf
*-v-*, *-u-* und *-s-*; Dehnungs-, Reduplikations- und Stammperfekt erst mit ihrer
Lektion. Sie stellen je eine
`forms`-Aufgabe (`data/task_definitions/la_basics.json`) und erscheinen im Reveal der
Übersetzung als Lexikonform („Gen. amīcī · m"). Die Aufgabendefinitionen einer Sprache
tragen ebenfalls `language` und gelten nur für Lexeme dieser Sprache; jede neue Richtung
braucht eine `monster_task_rule`.

**Französisch (*À plus!*, ADR 0008).** Wie Latein, mit `language: "fr"`, `lemma_fr`,
Ids `lex.fr.<buch>.…` und Dateien `fr_<buch>_unit<n>.json`. Die Aufgaben stehen in
`data/task_definitions/fr_basics.json`. Für die Daten gilt:
- **Akzente, Cédille, œ, Bindestrich und Apostroph genau wie im Buch.** Getippt werden
  müssen sie nicht, denn der Kampf vergleicht nachsichtig und blendet die richtige
  Schreibweise ein. Deshalb gehört eine Variante ohne Akzent **nie** in `lemma_fr_alt`,
  sie würde als exakt gelten, und die Einblendung fiele weg.
- **Nomen mit Artikel**, denn der Artikel ist Pflicht und trägt das Genus: `la maison`,
  `l'école`, `les vacances`. Keine Genus-Glosse in Klammern (`l'école (f.)`), denn jede
  Antwort ohne sie wäre unvollständig.
- **Weibliche und männliche Formen ausschreiben**, nicht in der Notation des Buchs
  (`ami(e)`, `petit, e`, `acteur/actrice`). Zwei Wörter mit eigener deutscher Seite
  (*der Freund* / *die Freundin*) werden zwei Lexeme. Ein Adjektiv trägt die männliche
  Form als `lemma_fr` und die weibliche in `lemma_fr_alt`, wenn das Buch beide nennt.
  Unterscheidet nur der Artikel (*le/la bénévole*), wird es **ein** Lexem mit beiden
  Artikeln in `lemma_fr`/`lemma_fr_alt` und beiden deutschen Formen. Zwei Lexeme hätten
  nach dem Abtrennen des Artikels denselben Prompt.
- Nomen mit *l'* tragen den unbestimmten Artikel als Alternative (`une étape`) und
  das Genus in `notes` (`f.`).
- Platzhalter wie im Buch (*qn*, *qc*). Der Evaluator kennt sie.
- Dossier → `unit`, Partie A/B/C → `part` 1/2/3 (wie die Lektionen im Lateinbuch).
  Die Anzeige („Dossier 2 · Partie A") steht unter `naming` in
  `assets/maps/<buch>/map.json` (`BookNaming`).
- Formen (`fr_*`) erst, wenn die Unit sie lernen lässt, samt Label in
  `TaskResolver.FORM_LABELS` und einer Definition in `fr_basics.json`. Konjugiert werden
  die unregelmäßigen Verben, mit Präsens, Passé composé und Conditionnel nach ADR 0008,
  Punkt 7 samt Nachtrag. Der Conditionnel trägt `unit`/`part` der lehrenden Partie, wenn
  das Verb früher steht. Regelmäßige Verben bekommen nur dann eine Form, wenn sie das
  Passé composé mit *être* bilden (reflexiv oder ein Verb der Bewegung). Diese eine Form
  ist das Passé composé, und das Verb trägt `irregular: true`. Sonst bekommen sie keine
  Formen, auch nicht *-ir* wie *finir*, *-dre* wie *attendre* und *-er* mit Stammwechsel
  (*gérer*, *effacer*), selbst wenn das Buch „wird wie … konjugiert" dazuschreibt.
- Verben früherer Bände stehen im Wort-Bonus `grundverben`
  (`fr_<buch>_unit<n>_grundverben.json`) nur mit Passé composé und, bei unregelmäßigem
  Stamm, Conditionnel.

**Zusätzliche Vokabeln zu einer Unit** (Wort-Bonus, ADR 0013), etwa eine Seite aus einem
anderen Band: eigene Datei `fr_<buch>_unit<n>_bonus.json`, jedes Lexem mit `book`, `unit`
der Unit, zu der der Bonus gehört, und `"bonus": "<thema>"`, ohne `part`. Dazu ein Punkt
`bonus/0/<thema>` mit `title` unter `areas` in `map.json`. Steht ein Wort schon im Buch,
bekommt das vorhandene Lexem `"also_bonus": [{"unit": <n>, "bonus": "<thema>"}]` statt
einer Dublette. Der Pack hebt sein `min_app_version` (ab 0.22.0).

**Sätze aus dem Buch** (ADR 0026), die Beispielsätze der dritten Spalte: am Lexem unter
`examples` als `[{ "key": "1", "de": …, "en": …, "en_alt": [...] }]`. `en` ist der Satz
aus dem Buch, ausgeschrieben, ohne „~“, „/“ und Klammern; `en_alt` nennt jede weitere
Fassung, die gilt, auch Kurz- und Langformen. Jede Fassung enthält das Stichwort, und der
deutsche Satz lässt kein anderes Wort zu. `key` bleibt fest, er trägt den Lernstand.
Dazu ein Punkt `bonus/0/examples` mit `title` unter `areas` in `map.json`. Der Pack hebt
sein `min_app_version` (ab 0.35.0).

**Einstiegsseiten einer Unit** (bei *À plus!* Auftaktseite und *Mots en contexte*) sind
immer ein Wort-Bonus `auftakt` der Unit, Datei `fr_<buch>_unit<n>_auftakt.json`, Titel
auf der Karte „Auftakt und Mots en contexte“. Kein Teil, keine Wörter ohne `part` in der
Unit-Datei.

**Keine Dubletten.** Dasselbe Wort unter zwei Lexem-Ids hat zwei Fortschrittsstände; die
Treffer verteilen sich, und keine der beiden Ids wird je gemeistert. Vor dem Anlegen
prüfen, ob das Wort schon existiert (auch in anderen Units und Büchern).

**Mehrfachübersetzungen** über optionale Arrays `lemma_en_alt` (bzw. `lemma_<sprache>_alt`) / `lemma_de_alt` — alle
gelten bei `translate` als richtig (Prompt zeigt weiter das primäre Lemma):
```json
{ "id": "lex.en.go", "type": "verb", "lemma_de": "gehen", "lemma_en": "go", "lemma_en_alt": ["walk"], "lemma_de_alt": ["laufen"], "tags": ["school"], "book": "access2", "unit": 1 }
```
So akzeptiert „gehen" → `go`/`walk` und „go" → `gehen`/`laufen`. Für reine Varianten
(z. B. `quick`/`fast`, `colour`/`color`) sind die Alt-Listen gedacht. Ist die Alternative
selbst ein eigenes Lernwort mit eigenen Aufgaben, lege besser ein zweites Lexem an.

**Grammatik-Notation darf im Lemma stehen** — `sb.`/`sth.`, `jn.`/`jm.`, `etwas`, `…` und
Klammern wie in `criticize sb. (for)` / `jn. kritisieren (wegen)`. Der `AnswerEvaluator`
behandelt sie beim Vergleich als optional, auf der Eingabe- *und* der Datenseite:

- Platzhalter sind untereinander gleichwertig. `criticize sb for`, `criticize sb. (for)`
  und `criticize somebody for` gelten alle als vollständig richtig. Getippt werden dürfen
  auch Kurzformen, die nicht im Buch stehen: `jmd.`, `jmdn.`, `jmdm.`.
- Klammerinhalte darf man tippen, mit oder ohne Klammern, oder weglassen. Das gilt auch
  für reine Erklärungen (`tragen (Kleidung)`, `die Süßigkeiten (Pl.)`).
- Wer nur den Kern tippt (`criticize`), bekommt den Treffer trotzdem; eingeblendet wird
  dann zusätzlich die vollständige Form. Deshalb ist die Notation kein Ärgernis mehr und
  soll ruhig im Lemma stehen — sie ist die Information über den Gebrauch.

Nicht toleriert werden Schreibvarianten (`criticise`) — die gehören in `lemma_en_alt`.
Zwei Dinge prüft `tests/lexeme_data_test.gd`: Klammern müssen balanciert sein, und beim
Weglassen aller optionalen Teile muss ein Kern übrig bleiben (ein Lemma, das nur aus
Notation besteht, wäre unauswertbar).

**Ein deutsches Lemma muss innerhalb seiner Unit eindeutig sein.** Der de→en-Prompt zeigt
nur `lemma_de`, akzeptiert aber ausschließlich das englische Wort *seines* Lexems — teilen
sich zwei Wörter einer Unit denselben Prompt, ist die Aufgabe geraten. Und weil ein Wort
erst als gemeistert gilt, wenn **beide** Übersetzungsrichtungen sitzen, bleibt dann auch
der Fortschrittsbalken der Unit stehen, obwohl der Spieler das Wort kann.

Aufgelöst wird das mit einer **Glosse in Klammern**, nicht mit einem zusätzlichen
`lemma_en_alt`: die Unit gibt eine Übersetzung vor, und die soll sie auch verlangen.
```json
{ "id": "lex.en.a2.neck",   "lemma_de": "der Hals",          "lemma_en": "neck" }
{ "id": "lex.en.a2.throat", "lemma_de": "der Hals (Kehle)",  "lemma_en": "throat" }
```
Es genügt, das speziellere der beiden Wörter zu glossieren. Die Glosse darf das gesuchte
englische Wort **nicht** verraten. Für die Auswertung kostet sie nichts: Klammerinhalte
sind optional, `Hals` bleibt also eine gültige en→de-Antwort und blendet nur die
vollständige Form ein. `tests/lexeme_data_test.gd` hält die Regel und nennt die Fälle;
gemessen wird am Schnitt der **vollständigen** Varianten von `AnswerEvaluator.variants()`
und der akzeptierten Antworten (`lemma_en` + `lemma_en_alt`), Lexeme ohne Prompt
(`excluded_task_types`) übersprungen.

Über Unit-Grenzen hinweg wird nicht geprüft — dort kollidieren zwei Prompts nur, wenn
beide Units zugleich im Scope stehen, und eine spätere Unit darf für dasselbe deutsche
Wort eine andere Übersetzung vorgeben.

Zwei Ausnahmen gibt es, und beide hängen daran, was im **Buch** steht:

- **Das Buch setzt die beiden gleich** (ein „= …" im Eintrag, ein „kurz auch: …"). Dann ist der
  geteilte Prompt keine Ratefrage, sondern eine Aufgabe mit zwei richtigen Antworten:
  beide Lexeme bekommen den Partner in `lemma_en_alt` (und, wo es die Wortart hergibt,
  eine Synonym-Relation in beide Richtungen — `relations_of` sieht nur
  `from_lexeme_id`). Das weicht die Unit-Vorgabe nicht auf, es gibt sie wieder.
- **Das Wort hat im Buch keinen eigenen Eintrag** — es steht nur im Wortfamilien-Kasten
  eines anderen, und das Buch unterscheidet die beiden Übersetzungen nicht. Eine Glosse
  wäre dann erfunden. Solch ein Lexem bekommt
  `"excluded_task_types": ["translate"]` und dazu ein `notes`, das die Buchstelle nennt:
  es bleibt im Bestand (en→de-Lesen der Nachbaraufgaben, Relationen), stellt aber keine
  Übersetzungsaufgabe mehr. Das Feld wirkt an **einer** Stelle
  (`Learnables.instances`), durch die Wave-Pool und Statistik beide gehen, und
  `PlayerProgress.masterable()` nimmt das Wort aus dem **Nenner** des
  Fortschrittsbalkens — sonst stünde die Unit dauerhaft auf „N-1 von N".
  Ein älterer Client kennt das Feld nicht und spawnte die Aufgabe weiter: der Pack, der
  ein solches Lexem ausliefert, braucht in `packs.yaml` ein passendes `min_app_version`.

### 2. Form (nur für Konjugation/Zeitformen) → `data/language/lexeme_forms/…json`
```json
{ "id": "form.eat.past", "lexeme_id": "lex.en.eat", "language": "en", "form_type": "past_simple", "value": "ate" }
```
`form_type`: `base` | `3sg_present` | `past_simple` | `past_participle` | `present_participle` | …

### 3. Relation (nur für opposite/synonym) → `data/language/lexeme_relations/…json`
```json
{ "id": "rel.big.small", "from_lexeme_id": "lex.en.big", "to_lexeme_id": "lex.en.small", "relation_type": "opposite", "confidence": 1.0, "review_status": "approved" }
```
`relation_type`: `opposite` | `synonym` | `confused_with` | `related`.
`opposite`/`synonym` erzeugen Aufgaben nur für Adjektive; `confused_with` erzeugt
`confusables`-Aufgaben (Verwechslungspaare, alle Wortarten, siehe unten) und sollte in
**beiden** Richtungen angelegt werden (`relations_of` schaut nur auf `from_lexeme_id`).
`related` ist Datenbestand ohne Aufgabe.

### Fachbegriff (Wehrgang, Multiple Choice) → `data/language/terms/…json`

Fachbegriffe mit ihrer Definition, gruppiert nach **Thema**. Gefragt wird im Wehrgang in
zwei Richtungen: Das Monster trägt den Begriff und vier Definitionen stehen zur Wahl, oder
es trägt die Definition und vier Begriffe stehen zur Wahl. Begriffe sind keine Lexeme.
Sie zählen nicht zu den Vokabeln einer Unit und erzeugen keine Tipp-Aufgaben. Begriffe
gibt es in jedem Buch, auch in einem Sprachbuch (z. B. Grammatikbegriffe im Latein).

Eine Datei je Unit, `<sprache>_<buch>_unit<n>.json`. Sie enthält ein Array von Themen, und
jedes Thema trägt seine Begriffe. `language`, `book` und `unit` stehen nur am Thema und
gelten für alle seine Begriffe.
```json
[
  {
    "id": "topic.<buch>.winde",
    "language": "de",
    "book": "<buch>",
    "unit": 3,
    "title": "Winde der Erde",
    "terms": [
      {
        "id": "term.<buch>.passat",
        "term": "Passat",
        "definition": "Beständiger Wind der Tropen, der das ganze Jahr aus östlicher Richtung zum Äquator hin weht.",
        "wrong_definitions": [
          "Beständiger Wind der mittleren Breiten, der das ganze Jahr aus westlicher Richtung weht.",
          "Wind der Tropen, der mit den Jahreszeiten seine Richtung wechselt und Regenzeiten bringt.",
          "Kalter Fallwind, der von einem Gebirge ins Tal stürzt."
        ]
      },
      {
        "id": "term.<buch>.monsun",
        "term": "Monsun",
        "definition": "Großräumiger Wind, der im Sommer vom Meer und im Winter vom Land her weht.",
        "wrong_definitions": [
          "Großräumiger Wind, der das ganze Jahr aus derselben Richtung zum Äquator weht.",
          "Tropischer Wirbelsturm, der über warmem Meer entsteht.",
          "Wind, der tagsüber vom Meer und nachts vom Land her weht."
        ]
      }
    ]
  }
]
```

**Thema**

| Feld | Pflicht | Bedeutung |
|---|---|---|
| `id` | ja | `topic.<buch>.<kürzel>`, eindeutig über alle Bücher |
| `language` | ja | Sprache der Begriffe: `de` für ein deutschsprachiges Fach, `en`, wenn sie im Englischbuch englisch gelernt werden |
| `book`, `unit` | ja | wie beim Lexem |
| `title` | ja | Überschrift des Themas, wie sie im Spiel steht |
| `terms` | ja | die Begriffe, in der Reihenfolge des Buchs |
| `objectives` | nein | Lernziele des Lehrplans zu diesem Thema, je `{ "id", "level", "title" }`: Id mit Lehrplanfassung vor dem Doppelpunkt (`ctfl4:FL-4.2.2`), Stufe (`K1`–`K3`) und Überschrift des Abschnitts. Alle, auch die ohne Begriff |
| `source` | mit `objectives` | der Lehrplan als `{ "title", "version" }`, steht auf den Karten hinter dem Lernziel |

**Begriff**

| Feld | Pflicht | Bedeutung |
|---|---|---|
| `id` | ja | `term.<buch>.<kürzel>`, eindeutig über alle Bücher |
| `term` | ja | der Begriff, wie er auf dem Schild steht (höchstens ~45 Zeichen) |
| `definition` | ja | die richtige Definition (höchstens ~220 Zeichen, sonst passen vier Karten nicht ins Bild). Hat das Fach ein offizielles Glossar (ISTQB), steht hier dessen Wortlaut; gekürzt nur, wenn er nicht auf die Karte passt, mit Vermerk in `notes` |
| `wrong_definitions` | empfohlen | eigens geschriebene falsche Definitionen, die plausibel klingen, am besten drei. Sie werden in der Richtung Begriff → Definition gezeigt |
| `scenarios` | nein | Fallbeispiele: kurze, konkrete Situationen (höchstens ~220 Zeichen), zu denen genau dieser Begriff passt. Mit mindestens einem gibt es die dritte Richtung Fallbeispiel → Begriff; das Spiel zeigt je Frage eines davon |
| `confused_with` | nein | Ids anderer Begriffe derselben Unit, die man mit diesem verwechselt. Sie kommen als erste falsche Karten, wenn der Begriff gesucht ist |
| `objective` | mit `objectives` am Thema | Id des einen Lernziels, zu dem der Begriff gehört. Passen mehrere, das, dessen Abschnitt ihn erklärt. Erscheint erst mit der Lösung und in der Statistik |
| `notes` | nein | Freitext für Zweifelsfälle, das Spiel liest ihn nicht |

**Falsche Antworten.** Die wichtigste Zutat sind die `wrong_definitions`: Sie prüfen, ob
der Begriff verstanden ist, und nicht nur, ob man die Definitionen der Nachbarn
auseinanderhalten kann. Gute falsche Definitionen klingen wie die richtige, verwechseln
aber ein entscheidendes Merkmal (Richtung oder Jahreszeit vertauscht).
Fehlen welche, füllt das Spiel mit den Definitionen anderer Begriffe auf, zuerst aus
demselben Thema, dann aus der übrigen Unit.

In den Richtungen Definition → Begriff und Fallbeispiel → Begriff sind die falschen
Antworten andere Begriffe: zuerst die aus `confused_with`, dann aus demselben Thema, dann
aus der übrigen Unit.

**Fallbeispiele** fragen, ob man den Begriff in einer Lage wiedererkennt („Ein Kunde kann
im Webshop nicht bezahlen, weil der Knopf ‚Kaufen‘ nichts tut.“ → Fehlerwirkung). Die
Situation nennt weder den Begriff noch seinen Wortstamm und passt zu keinem anderen
Begriff der Unit ebenso gut, auch nicht zu einem Ober- oder Unterbegriff. Hat ein Begriff
Fallbeispiele, gehört die Richtung zu seiner Meisterung (ADR 0035).

**Lernziele** stammen aus einem Lehrplan, nicht aus eigener Feder. Vor dem Übernehmen von
Nummern und Überschriften dessen Nutzungsbedingungen prüfen und die Rechteinhaber im
Handbuch nennen (Kapitel „Der Wehrgang“, „Quellen“). Den Wortlaut der Lernziele nicht übernehmen.

Stehen mehr als drei `wrong_definitions` da, zieht das Spiel bei jeder Frage drei davon
zufällig. Mehr sind also gut: Die Karten wechseln von Lauf zu Lauf.

**Regeln** (`tests/term_data_test.gd` prüft Felder, Ids, Längen, die Mindestzahl, den
wörtlichen Begriff in Definition und Fallbeispiel, die Ids in `confused_with` und die
Lernziele):
- Eine Unit hat mindestens vier Begriffe, sonst fehlen in der Richtung
  Definition → Begriff die falschen Antworten. Ein Thema darf kleiner sein.
- Die Definition nennt den Begriff nicht als ganzes Wort, sonst ist die Frage geschenkt.
  Gemeinsame Wortteile (Versicherung in der Definition der Sozialversicherung) sind
  erlaubt, solange sie die Antwort nicht verraten.
- Keine zwei Definitionen einer Unit passen auf denselben Begriff, sonst sind zwei Karten
  richtig.
- Falsche Definitionen sind ungefähr so lang und so formuliert wie die richtige, bis zum
  Satzanfang und Schlusspunkt. Ist die richtige Antwort immer die längste oder die einzige
  mit Punkt, erkennt man sie ohne Wissen.
- Eine falsche Definition darf nicht doch zutreffen. Im Zweifel lieber weglassen.

**Ins Spiel.** Jede Unit mit Begriffen bekommt auf ihrer Gebietskarte den Ort „Wehrgang“
(`rampart` unter `areas` in `map.json`; ohne Punkt steht er neben dem Boss). Setzt
`map.json` für ein Thema einen Punkt `rampart/<thema-id>` (z. B. `rampart/topic.istqb.statisch`),
bekommt dieses Thema einen eigenen Wehrgang, der nur seine Begriffe fragt; `map_lab` bietet
die Orte wie die Teile an. Ohne solche Punkte bleibt es bei dem einen Wehrgang (so bei `gk10`).
Ein Fach ohne Vokabeln (z. B. `gk10`, `istqb`) braucht dazu:
- einen Pack `language-<buch>` mit `include: "terms/<sprache>_<buch>_*.json"` in
  `packs.yaml`. Offen oder geschützt richtet sich nach der Quelle (siehe oben). Offen:
  `distribution: open` und eine Lizenz aus `open_licenses`. Geschützt: das Buch in
  `protected_books` und ein eigener Zugangscode als GitHub-Secret im Content-Repo,
  eingetragen in `.github/workflows/packs.yml`,
- `assets/maps/<buch>/` mit `book.webp`, je Unit `unit<n>.webp` und einer `map.json` mit
  `naming` (`title`, `unit`, `color`, bei Bedarf `unit_names` wie `{"1": "CTFL"}`
  und `part_names` wie `{"1": ["Intro", "Topic 1"]}`), `units`, `areas.<n>.rampart` (und je Thema
  `areas.<n>.rampart/<thema-id>`) und `themes`, dazu
  den Pack `maps-<buch>`. Der Weg steht als Punktliste unter `path`; verzweigt er (ein
  Buch, dessen Stufen alle von einer ausgehen), bekommt jeder weitere Ast einen eigenen
  Schlüssel `path/2`, `path/3` …, in `map_lab` je ein Eintrag der Auswahl. Ältere Clients
  zeichnen nur `path`, ein Kartenpack mit Ästen hebt deshalb sein `min_app_version`.

Unter `cutscenes` (`{"1": {"scene": "plan", "title": "Auf dem Holzweg"}}`) nennt `map.json` die Szene, die eine ganz gemeisterte Unit
belohnt (ADR 0044); sie liegt unter `scenes/cutscenes/<name>.tscn`.
`title` ist der Titel des versteckten Erfolgs dieser Unit, je Unit ein eigener. Eine neue Szene
braucht dazu ein Erfolgsbild `cutscene_<name>.webp`.

### 4. Aufgaben-*Regel* → `data/task_definitions/…json`
Beschreibt eine **Regel**, was abgefragt wird — **nicht** pro Wort, sondern einmal pro
Aufgabentyp/Richtung. Der `WaveGenerator` kombiniert sie zur Laufzeit mit allen passenden
Lexemen. Für die vorhandenen Typen (translate/opposite/synonym/conjugation) existieren die
Definitions bereits; ein neues Wort braucht hier **keine** neue Zeile.
```json
{ "id": "def.translate.de_en", "task_type": "translate", "direction": "de_to_en", "allowed_types": ["*"], "difficulty": 1 }
{ "id": "def.opposite", "task_type": "opposite", "direction": "en_to_en", "requires_relation": "opposite", "allowed_types": ["adjective"], "difficulty": 3 }
{ "id": "def.conj.past_simple", "task_type": "conjugation", "direction": "en", "requires_form": "past_simple", "allowed_types": ["verb"], "difficulty": 2 }
```
```json
{ "id": "def.confusables", "task_type": "confusables", "direction": "de_to_en", "requires_relation": "confused_with", "allowed_types": ["*"], "difficulty": 3 }
```
`task_type`: `translate` | `opposite` | `synonym` | `confusables` | `conjugation` | `tense` | `fill_gap`* | `sentence`*.
`confusables` zeigt die deutsche Bedeutung + beide englischen Kandidaten des Verwechslungspaars
(z. B. „sich leihen — borrow oder lend?") und akzeptiert das passende Lemma.
`direction`: `de_to_en` | `en_to_de` | `en_to_en` | `en` (Konjugation).
`allowed_types`: welche Lexem-`type`s die Definition annimmt (`["*"]` = alle) — verhindert
unmögliche Kombinationen (z. B. Adjektiv konjugieren).
`requires_relation` (opposite/synonym) bzw. `requires_form` (conjugation/tense): nur Lexeme,
die die Relation/Form besitzen, werden zu Kandidaten; die Enumeration expandiert über die
tatsächlich vorhandenen Relationen/Formen.
`requires_example: true` (`example`): je Buchsatz unter `examples` am Lexem eine Aufgabe,
nur im Bonus „Sätze aus dem Buch" der Unit (ADR 0026).
`difficulty`: Basis-Schwierigkeit der Aufgaben-*Art*. Sie ist das `t` im Netto-Maß `t - c`
und trägt Tempo, Punkte und Erfahrung — sie schaltet **keine** Aufgabentypen frei oder aus;
die Wellen-Schwierigkeit filtert den Pool nicht. (\*`fill_gap`/`sentence` sind vorerst zurückgestellt.)

Der Fortschritt wird pro **`learnable_id`** geführt (Task-Typ + Richtung + Lexeme/Form/Relation,
z. B. `translate:de_to_en:lex.en.cat`, `opposite:lex.en.big:lex.en.small`,
`confusables:lex.en.borrow:lex.en.lend`, `conjugation:lex.en.go:past_simple`) —
Schema in `TaskResolver.learnable_id()`.

## Monster hinzufügen → `data/monsters/…json`
Monster sind **reine Darstellung** — kein `speed`, keine `difficulty` (Geschwindigkeit ist
Schwierigkeit, siehe unten). Welcher Aufgabentyp welches Monster spawnt, legt eine
`monster_task_rule` fest.
```json
{ "id": "monster.wraith", "name": "Schemen", "hp": 1, "model": "res://assets/models/monsters/Wraith.glb", "model_scale": 2.4, "model_yaw": 0.0 }
```

## Aufgabe↔Monster verknüpfen → `data/monster_task_rules/…json`
```json
{ "id": "mrule.opposite.en_en", "task_type": "opposite", "direction": "en_to_en", "monster_type": "monster.skeleton_warrior", "base_damage": 12, "weight": 1.0 }
```
`base_damage` ist der Schaden in Welle 3; die Wellen davor machen weniger, jede danach mehr
(`WaveGenerator.wave_damage_scale`). Die Regel trägt **weder Tempo noch Punkte**. Beide sind Projektionen der Schwierigkeit und
entstehen ausschließlich aus `task_definition.difficulty` + der `PlayerProgress.confidence`
der konkreten Aufgabe + der Wellen-Schwierigkeit (siehe `docs/ARCHITECTURE.md`,
„Tempo = Schwierigkeit"):
- Ein schwererer Aufgabentyp macht das Monster **langsamer** (mehr Zeit zum Abrufen), nicht schneller.
- Und er gibt **mehr Punkte** — je schwerer (auch: je unsicherer der Spieler), desto höher der Reward.

## Boss hinzufügen → `data/bosses/…json`
```json
{
  "id": "boss.grammar_golem",
  "name": "Der Satzmeister",
  "hp": 3,
  "sentence_rule": { "count": 5, "grammar_tags": ["past_simple"] }
}
```
Ein Boss trägt seit ADR 0004 keine Sätze selbst, sondern eine `sentence_rule`: welche Sätze
zu ihm passen (`grammar_tags`, optional `difficulty_max`) und wie viele er stellt. Der
Vorrat kommt aus dem Bereich des Laufs (`SentenceSelector.pool_for_boss`), die Sätze liegen
im Submodule, je Unit eine Datei unter `sentences/` und `sentence_lexemes/`, erzeugt nach
einer nicht öffentlichen Generierungsvorgabe. Bewertet wird gegen den Schlüssel am Satz
(`docs/ARCHITECTURE.md` „Sätze bewerten").

## Welle hinzufügen → `data/waves/…json`
```json
{
  "id": "wave.forest_2",
  "name": "Tiefer Wald",
  "time_pressure": "medium",
  "spawns": [
	{ "count": 8, "interval": 2.0, "task_pool": { "task_types": ["translate"], "tags": ["animals"] } }
  ]
}
```
`time_pressure`: `none` | `low` | `medium` | `high`. Ein Spawn nennt **kein** Monster mehr —
der `WaveGenerator` wählt aus dem `task_pool` eine (bevorzugt in dieser Welle noch nicht gezeigte, darin fällige/neue) Aufgabe und leitet
das Monster über die `monster_task_rules` ab. `task_pool`-Felder (alle optional):
`task_types` (Liste), `direction`, `tags` (Lexem-Tags). Ein `difficulty_max` wird nicht mehr
ausgewertet.
Eine Boss-Welle nutzt statt `spawns` das Feld `"boss": "<boss-id>"`.

## Zauber hinzufügen → `data/spells/…json`
Zauber sind Verbrauchsgegenstände: im Laden mit Gold gekauft, im Kampf mit der Ziffer
ihres Platzes eingesetzt, danach weg (`docs/adr/0014-zauber-zum-verbrauchen.md`). Nicht zu
verwechseln mit den Skills des Fähigkeitsbaums weiter unten.
```json
{
  "id": "spell.frost",
  "name": "Frost",
  "description": "Die Monster auf dem Feld frieren zehn Sekunden lang ein.",
  "icon": "❄",
  "effect": "freeze",
  "params": { "duration": 10.0 },
  "price": 15
}
```
`description` steht im Laden und spricht den Spieler an; `icon` ist ein Zeichen, das die
Schrift kennt (im Laden prüfen: `menu_lab -- --shoot --spells`). Die Wirkungen und ihre
`params` stehen im ADR: `reveal_alts` und `slow` mit `scope` (`field` oder `wave`), `slow`
dazu `factor`, `reveal_initial` und `recall` ohne, `weaken` mit `share`, `block` mit `count`
und `duration`, `freeze` mit `duration`, `strike` ohne, `heal` und `armor` mit `amount`.
Ein vorhandener Effekt braucht nur die JSON-Datei. Ein **neuer** `effect` kommt in
`SpellCaster.EFFECTS` und bekommt je einen Zweig in `can_cast` (bewirkt er gerade etwas?)
und `cast`; `tests/spell_caster_test.gd` prüft, dass jeder Zauber der Daten einen
bekannten Effekt hat. Ein neues Feld heißt: `min_app_version` des `game`-Packs heben.

## Skill-Knoten hinzufügen → `data/skills/…json`
Eine Datei je Baum. Der erste Eintrag ist der Baum-Kopf, die übrigen sind seine Knoten:
```json
[
  { "id": "tree.timeweaver", "kind": "tree", "order": 3, "name": "Zeitwandler",
	"description": "Solange du tippst, dehnt sich die Zeit.", "color": "#b38ce6" },
  { "id": "skill.time.deep", "kind": "skill", "tree": "tree.timeweaver",
	"tier": 1, "branch": 0,
	"name": "Zähe Zeit", "icon": "🕸", "description": "Die Zeit wird zäher.",
	"cost": 1, "requires": [], "effects": { "slow_factor": -0.04 } },
  { "id": "skill.time.rift", "kind": "skill", "tree": "tree.timeweaver",
	"tier": 2, "branch": 0,
	"name": "Zeitriss", "icon": "🌀", "description": "Die Zeit steht beim Tippen fast still.",
	"cost": 2, "requires": ["skill.time.deep"], "effects": { "slow_factor": -0.04 } }
]
```
- `tier` ist der **Abstand vom Anfangspunkt**, `branch` die Stelle im Fächer: der Screen
  zeichnet ein Netz, in dem jeder Baum von seinem eigenen Punkt nach außen aufgeht. Ein
  Ast bleibt über alle Stufen auf demselben Strahl, die Wurzel steht allein auf der Achse.
  **Positionen stehen NICHT in der JSON** — `SkillTree.layout()` rechnet sie aus diesen
  zwei Feldern, ein vierter Baum verschiebt die vorhandenen von selbst. Wer einen Knoten
  anders haben will, zieht ihn in `scenes/dev/skill_tree_lab.tscn` („Knoten verschieben",
  „Speichern"). Das schreibt `assets/ui/skill_tree/layout.json`, und nur die gesetzten Ids
  weichen von der Rechnung ab. Zwei Knoten mit
  demselben `tree`/`tier`/`branch` lägen übereinander — `tests/skill_data_test.gd` meldet das.
- `color` am Baum-Kopf (`"#b38ce6"`) färbt Knoten und Linien des ganzen Baums, `icon` ist
  das Zeichen im Kreis. Beides ist optional: ohne `color` wird der Baum grau, ohne `icon`
  steht ein Stern im Knoten — sichtbar, aber erkennbar unfertig.
- `requires` zeigt auf Knoten **desselben** Baums und auf eine **niedrigere** Stufe.
- `cost` sind Skillpunkte; ein großer Knoten kostet mehrere.
- `effects` ist ein Dictionary und **additiv** auf den Grundwert. Erlaubt sind nur die
  Schlüssel aus `SkillTree.EFFECT_KEYS`: `heal_per_correct`, `fortress_armor` (Vorrat),
  `armor_regen` (Instandsetzung je Wellenstart), `max_health`, `slow_factor` (negativ = tiefere Zeitlupe),
  `first_person` (> 0 schaltet die Ich-Sicht frei), `walk_speed` (Anteil auf das Lauftempo der Ich-Sicht) und
  `charge` (> 0: Sturmangriff bei jedem Treffer in der Ich-Sicht) und `bow` (> 0: Bogen in
  der Ich-Sicht; mit `charge` zusammen wechselt Tab) und `explosive_arrow` (> 0: ein
  Bogentreffer platzt als Feuerball mit Rauch, nur das Bild) und `auto_catapult` (> 0: die
  Katapulte der vollen Festung schießen Monster mit gemeisterter Aufgabe ab, ohne Lernstand
  und Erfahrung) und `monster_speed` (Anteil aufs Lauftempo aller Monster, negativ =
  langsamer, ab −50 % geklemmt) und `spawn_gap` (Anteil mehr Abstand zwischen zwei Spawns)
  und `item_slots` (Zauberplätze mehr, liest `Inventory.slot_count`). `monster_speed` und
  `spawn_gap` wirken hinter der Tempo-Formel und lassen Punkte und Erfahrung unberührt.
  Ein neuer Schlüssel braucht einen Eintrag dort **und** ein `apply_skills`, das ihn liest.

Die Beträge sind reine Balance und ohne Code-Änderung justierbar. Was sich nicht ändern
darf, ohne den Screen anzufassen: dass ein Baum sich verzweigt — `tests/skill_data_test.gd`
besteht darauf, dass jeder Baum irgendwo eine Stufe mit zwei Ästen nebeneinander hat.
Einzelne Stufen dürfen einen einzigen Knoten tragen.

## Bewegung auf einer Gebietskarte → `assets/maps/<buch>/map.json` (`ambience`)

Wasser, Wasserfälle, Nebel, Flugsand, Rauch, Glut, Fackeln, Vulkane und Staubteufel einer
Gebietskarte, dazu Vogelflächen und Wetter (`docs/ARCHITECTURE.md` „Karte und Laufanfrage“).

**Setzen:** in `scenes/dev/map_lab.tscn`, in der Leiste rechts.
- Oben einen Effekt wählen, oder Art wählen und „+ Effekt“ drücken. Jedes „+ Effekt“ legt
  einen neuen Eintrag an — auch zwei Nebelfelder mit eigener Dichte, Richtung usw.
- Eine Fläche (`water`, `falls`, `mist`, `birds`, `drift`) malt man in ihre Maske
  (`assets/maps/<buch>/unit<n>_<art>.webp`, die weiteren einer Art `<art>2`, `<art>3` …;
  der Eintrag trägt dann `"mask": "mist2"`): links malt, rechts radiert, „Rückgängig“
  (Strg+Z) nimmt den letzten Strich zurück. Pinselgröße, Härte des Randes und Stärke stehen
  in der Leiste; halbe Stärke heißt halbe Bewegung. Einen weichen Rand ruhig etwas ins Ufer
  laufen lassen.
- Eine Quelle (`smoke`, `ember`, `torch`, `volcano`, `dust_devil`) setzt die rechte Maustaste. Ein Vulkan
  sitzt mit dem Punkt im Krater; er glimmt und raucht und bricht auf einen Klick im Spiel aus. Ein
  Staubteufel steht mit dem Punkt am Fuß auf offenem Sand; er wandert ein Stück hin und her und
  zerstiebt auf einen Klick. Die linke wählt eine Quelle, einen Ort oder einen Wegpunkt, Ziehen
  verschiebt, Entf löscht.
- Wetter (`clouds` Wolkenschatten, `gust` Sandböe) liegt über der ganzen Karte, ohne Maske und
  Punkt, je Art einmal; eingestellt wird es nur mit den Reglern. Wolkenschatten fallen nur aufs
  Land: frei bleibt, was die Farbe der linken oberen Bildecke hat. Die Böe zieht alle `every`
  Sekunden für `span` Sekunden über die Karte.
- Die Leiste zeigt nur, was zum Effekt passt: die Karte mit Maske oder den Ausschnitt um die
  Quelle, Art und Intensität (`intensity`, 0–2), bei Wasser die Form (`style`, Feld oder
  Ringe), bei Quellen die Größe (`size`), bei Flächen den Pinsel. Gewohnte Werte schreibt
  die Werkbank nicht in `map.json`.
- „Speichern“ schreibt `map.json` und die Masken; eine gelöschte Fläche verliert ihre
  Maske. Neue Masken sieht das Spiel nach `tools/godot.sh --import`.

**Prüfen:**
```bash
GODOT_WINDOW=1 tools/godot.sh res://scenes/dev/map_lab.tscn -- --shoot --book=<buch> --unit=<n> [--outline] [--crop=x,y,w] [--later] [--select=N] [--style=rings]
# Klick ins Bild als Bildfolge (…_poke<n>.png), mit Probe-Quelle und Fang, lange gedrückt
# (--hold), mehrfach (--pokes=5 reizt den Vulkan), zu eigenen Zeitpunkten (--shots=s,s,…)
# mit einer Probe-Fläche als Kreis (--area=birds,x,y,r, r in Bildhöhen) und mit Probe-Wetter
# samt Reglern (--sky=gust,every:8,span:6):
GODOT_WINDOW=1 tools/godot.sh res://scenes/dev/map_lab.tscn -- --shoot --book=<buch> --unit=<n> --poke=x,y [--catch] [--spot=volcano,x,y,size] [--area=birds,x,y,r] [--sky=clouds] [--hold] [--pokes=N] [--shots=0.5,2]
```
Ein ungültiger Eintrag fällt im Spiel weg, `tests/map_screens_test.gd` meldet ihn, ebenso
eine Fläche ohne Maske und eine Maske ohne Eintrag.

## Neue Mechanik hinzufügen
Neues System als eigenes Script/Szene anlegen, das relevante `EventBus`-Signale
abonniert (z. B. `monster_defeated`, `answer_submitted`). Kein bestehendes System
muss das neue kennen. Braucht die Mechanik neue Ereignisse, ein Signal im
`EventBus` ergänzen (additiv).

## Wie kommt neuer Stoff zum Spieler?

Eine JSON-Datei im Repo ist im *Entwicklungs*-Spiel sofort da — beim Spieler nicht. Die
verteilte EXE enthält **keine** Sprachdaten (`data/language/*` ist aus dem Export
ausgeschlossen); sie holt Inhalte als **Content-Packs** nach `user://content/<pack-id>/`.
Hintergrund: `docs/ARCHITECTURE.md` („Ausliefern: zwei getrennte Update-Kanäle").

Der Weg einer neuen Datei:

1. **Ablegen und committen** — Sprachdaten im privaten Submodule `data/language/`,
   Spielkonfiguration im Hauptrepo unter `data/`.
2. **Zuordnen.** Jede Datei muss von genau einem Pack in `packs.yaml` (im Content-Repo)
   beansprucht werden. Passt kein Muster oder passen zwei, **bricht der Build ab** —
   Absicht: eine unklare Datei darf nicht versehentlich im offen verteilten Pack landen.
   Neues Buch = neuer Pack-Eintrag. Stammt der Stoff aus einem Schulbuch, ist er geschützt
   (`distribution: protected`, `password_env`, `key_version`, das Buch-Kürzel zusätzlich in
   `protected_books`). Ist er selbst erstellt oder frei zugänglich, ist er offen
   (`distribution: open`, Lizenz aus `open_licenses`).
3. **Bauen** — der Workflow im Content-Repo baut die Packs und hängt sie an das Release
   mit dem festen Tag `packs` im Transport-Repo. Eine Änderung unter `data/` im Hauptrepo
   stößt denselben Workflow per `repository_dispatch` an; lokal prüfen:
   `python3 tools/packs/build_packs.py --config data/language/packs.yaml \
   --source language=data/language --source game=data --source maps=assets --dry-run` (die
   `--source` sind die `roots` der Konfiguration; ohne sie bricht der Lauf ab).
4. **Holen** — der Spieler sieht den Pack unter „Inhalte" mit Version und Größe,
   geschützte Packs erst nach Eingabe des Zugangscodes.

Was das für Autoren heißt:

- **Nur die `id` zählt.** Dateinamen dürfen sich ändern, IDs nicht: der Installer erkennt
  eine zurückgezogene Datei am Namen und entfernt sie, eine geänderte `id` ist dagegen ein
  neuer Eintrag und der alte bleibt beim Spieler liegen, bis seine Datei verschwindet.
- **Ein Pack überschreibt Eingebautes** bei gleicher `id` — so lassen sich Werte
  korrigieren, ohne eine neue EXE zu verteilen.
- **Ein neues Feld, das Code braucht, braucht `min_app_version`.** Sonst bekommt ein
  Spieler mit alter EXE Daten, die sie nicht versteht. Die Nummer in `packs.yaml`
  hochziehen, und zwar **beim Pack, in dem die Datei liegt** — global gesetzt sperrt sie
  auch die Packs, die von dem Feld nichts wissen. Ältere Apps blockieren den Pack dann
  sichtbar statt still falsch zu spielen.
- **Felder kommen dazu, sie werden nicht umbenannt oder entfernt.** Der Kanal hält je Pack
  nur die neueste Datei vor; es gibt nichts, was einem alten Client stattdessen
  ausgeliefert werden könnte.
- **Nutzer-Meldungen (⚑) landen nicht im Content**, sondern in
  `user://lexeme_flags.json`. Eine gemeldete Datei wird also weiter aktualisiert; die
  Meldung selbst ist im Repo nicht zu sehen — sie muss aus dem Spiel abgeschrieben werden.

## Checkliste
- [ ] Eindeutige `id` im Schema `kategorie.name`.
- [ ] Referenzierte IDs existieren (Welle → Monster/Boss; Boss/Monster → Sprite-Pfad).
- [ ] Gültiges JSON (die Registry loggt Fehler in die Godot-Konsole).
- [ ] Spielstart zeigt die neuen Zahlen in der Content-Übersicht.
- [ ] Von genau einem Pack in `packs.yaml` beansprucht (`build_packs.py --dry-run` läuft
	  grün) — sonst kommt die Datei beim Spieler nie an.
- [ ] Jede Referenz zeigt in den eigenen Pack (Form/Relation/Satz → Lexem, Welle → Boss,
	  Regel → Monster). Der `--dry-run` prüft das mit; eine Relation eines Buch-Worts auf
	  ein anderes Buch ist ein Datenfehler, keine Ausnahme (`docs/PACK_FORMAT.md`).
- [ ] Braucht die Datei neuen Code? Dann `min_app_version` des Packs hochziehen, in dem
	  sie liegt (nicht die globale in `packs.yaml`).
