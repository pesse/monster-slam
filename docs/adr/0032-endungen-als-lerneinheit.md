# ADR 0032 — Endungen als Lerneinheit: Deklination und Konjugation im Lateinischen

Status: **Angenommen** · Datum: 2026-11-17 · ergänzt ADR 0007, 0009, 0011, 0012

## Kontext

Latein kennt bisher nur die Stammformen (`la_genitive`, `la_gender`, `la_present_1sg`,
`la_perfect`, `la_ppp`). Tabellen über die Stammformen hinaus stehen in ADR 0007 unter
„Nicht gebaut“. In der Schule werden sie aber geübt und abgefragt: die fünf Fälle in
Singular und Plural, dazu Präsens, Imperfekt, Perfekt und Imperativ.

Als Form am Wort, wie die Konjugation im Französischen (ADR 0008), wären das bei 58 Nomen
eines Abschnitts 580 Aufgaben, nur für die Deklination. Sie verdrängten die Vokabeln, wie
die *-ed*-Formen in Access 4 (ADR 0009, Nachtrag 6), nur zehnmal stärker. Dabei übte das
Kind 58-mal dieselbe Regel. Gelernt wird nicht *amīcōrum*, sondern „o-Deklination,
Genitiv Plural“, und das Wort trägt die Endung nur.

Die Daten tragen schon, was jede regelmäßige Form bestimmt: Lemma, Genitiv und Genus beim
Nomen, Infinitiv, 1. Person und Perfekt beim Verb.

## Entscheidung

1. **Eine Endung ist eine eigene Lerneinheit**, ohne Lexem: eine Zelle einer Tabelle,
   z. B. `la.decl.3.gen_pl` oder `la.pres.a.3pl`. Sie hat einen Lernstand wie jede andere
   Aufgabe, mit eigener `learnable_id` (`ending:la:<zelle>`), und eine `task_definition`
   (`task_type: "ending"`), deren `difficulty` in `t - c` eingeht.
2. **Umfang.** Tabelle mal Zelle; eine Endung, die zwei Klassen gleich bilden, ist eine
   Einheit (`LatinMorphology.SHARES_WITH`: die gemischte Konjugation geht in i- bzw.
   konsonantisch auf, das o-Neutrum in o, die Varianten der 3. in die 3.):
   - Deklination: a, o (m/n), 3. (konsonantisch, i-Stamm, Neutrum), u, e, je zehn Zellen
     (Nominativ, Genitiv, Dativ, Akkusativ, Ablativ, je Singular und Plural).
   - Präsens und Imperfekt: je fünf Klassen (a, e, i, konsonantisch, gemischt) × sechs
     Personen.
   - Imperativ: fünf Klassen × Singular/Plural.
   - Perfekt: sechs Personen, für alle Klassen gleich (Stamm aus `la_perfect`).

   Zusammen gut 130 Einheiten.
3. **Die Formen werden gerechnet, nicht gespeichert.** `LatinMorphology` (`src/learning/`)
   bildet sie aus den vorhandenen Daten:
   - Nomen: Nominativ Singular aus dem Lemma, der Stamm aus `la_genitive`, die Deklination
     aus der Genitivendung, das Neutrum aus `la_gender`. Das Genus bestimmt die
     Deklination nicht (*māter, mātris* f gehört zur 3.).
   - Verb: die Klasse aus Infinitiv und `la_present_1sg` (*-āre*, *-ēre*, *-īre*, *-ere*
     mit *-ō* oder *-iō*). *-ēre* und *-ere* trennt nur das Makron; die Daten tragen es.
   - i-Stämme der 3. Deklination werden aus dem Lemma abgeleitet, nicht als Feld gespeichert:
     gleichsilbig auf *-is*/*-ēs*, auf *-s*/*-x* mit zwei Konsonanten vor der
     Genitivendung, Neutra auf *-e*/*-al*/*-ar*. „Nur Plural“ erkennt der Genitiv auf
     *-um*/*-ōrum*/*-ārum*. Die e-Deklination braucht ein Lemma auf *-ēs* (*deus, deī* ist o).
   - Nicht gefragt wird, was die Aufgabe zeigt oder was das Wort ohnehin lehrt: Nominativ
     Singular, ein gezeigter Genitiv, 1. Person Präsens und Perfekt.
4. **Ausnahmen gehören zum Wort, wie bei den unregelmäßigen Verben (ADR 0009).** Was nicht
   aus Lemma, Genitiv und Genus bzw. Infinitiv, 1. Person und Perfekt nach der Regel seiner
   Klasse folgt, steht ausgeschrieben in `lexeme_forms` (neue Formtypen je Zelle, z. B.
   `la_abl_pl`, `la_pres_2sg`, `la_imp_sg`). Das Lexem trägt `irregular: true`, die Formen
   zählen zur Meisterung des Wortes und laufen im normalen Kontingent. Beispiele: *vīs*,
   *domus*, *deus*, *locus*; *esse*, *posse*, *īre*, *velle*, *nōlle*, *ferre* und ihre
   Komposita; *dīc!*, *dūc!*, *fac!*, *fer!*. Ausgeschrieben werden nur Zellen, die es gibt
   (*vīs* hat keinen Genitiv und Dativ Singular).

   **Hat ein Lexem eine Zelle als Form, trägt es diese Endung nicht.** *esse* ist für keine
   Präsensendung ein Träger, *dīcere* nur für den Imperativ Singular nicht. Eine Zelle hat
   damit genau eine Wahrheit: die ausgeschriebene Form oder die Rechnung.

   ADR 0009 Punkt 2 bekommt einen Absatz für Nomen; der Test, nach dem jedes Lexem mit
   `irregular` ein Verb ist, wird darauf erweitert.
5. **Die Aufgabe:** ein Trägerwort mit Lexikonform und die Zelle, also „rēx, rēgis m →
   Akk. Pl.“ oder „mittere, mittō → 3. Pl. Imperfekt“. Getippt wird nur die Form, ohne
   Pronomen; Makrons werden wie immer gefaltet. Den Genitiv zu zeigen ist Absicht: Er ist
   eine eigene Aufgabe am Wort, und ein falscher Stamm soll nicht die Endung belasten.
   Lernstand bekommt nur die Endung, nicht das Trägerwort.
6. **Trägerwort:** eines aus der laufenden Lektion bzw. dem Scope, dessen Klasse passt und
   das die Zelle nicht ausgeschrieben hat; sonst ein Wort derselben Klasse aus einer
   früheren Lektion des Buchs. Bei Perfektendungen muss das Perfekt des Wortes eingeführt
   sein (ADR 0011 Punkt 2). Gibt es keins, kommt die Endung nicht in den Pool.
7. **Gespielt wird in den normalen Runden**, eingestreut zwischen die Übersetzungen, nicht
   in einem Bonus. Weil die Endung an keinem Wort hängt, muss die Lektion, die sie
   einführt, keine alten Wörter nachholen (anders als ADR 0012). Ab ihrer Lektion steht
   sie in jedem Lauf dieser und jeder späteren Lektion im Pool.
8. **Obergrenze je Welle:** höchstens `ENDING_SHARE` der Monster einer Welle tragen eine
   Endung (Start: ein Viertel). Nomen- und Verbendungen teilen sich das Kontingent.
   Innerhalb davon wählt die übliche Reihenfolge nach Fälligkeit und Confidence.
9. **Einführung:** Fälle, Präsens, Imperfekt und Imperativ gelten ab Lektion 1, die
   Perfektendungen ab dem eingeführten Perfekt des Trägerworts (`ContentRegistry.form_in_scope`,
   ADR 0011). Futur gibt es nicht. Eine Zeitleiste je Buch kann später nachschärfen, ohne
   Lernstand zu verlieren: Er hängt an der Endung, nicht an der Lektion.
10. **Nicht zur Festung.** Die Festungsstufe misst weiter die Wörter (Issue #21), und
    Endungen bewegen den Ring der Karte nicht. Ihr Stand wird aus `PlayerProgress`
    gerechnet, ohne eigenen Speicher. Die Statistik (Reiter „Fortschritt“) und die Buchkarte
    (Knopf „Endungen“, Overlay `EndingSheet`) zeigen ihn als Tabelle (`EndingTable`):
    Zeilen sind Zellen, Spalten Klassen, das Feld trägt die Endung und die Farbe des Stands.
    Eine geteilte Endung steht in jeder ihrer Spalten. Die Karte zählt das ganze Buch.
    Auf der Gebietskarte wählt „Alles ▾“ (`RunRequest.want_content`), was ein Level
    abfragt: Grundformen, Deklinationen, Konjugationen. Ohne Grundformen bleiben nur
    Endungen, die Obergrenze aus Punkt 8 greift dann nicht, weil sonst nichts da ist. Die
    Wahl gehört wie der Satz-Schalter (ADR 0026) dem Lauf, nicht dem Profil, und steht nicht
    in `RunSave`.
11. **„Für eine Arbeit üben“** (`TestLists`, `TestPlaylist`):
    - Neben Wörtern und Form-Boni hat das Buch Zeilen für Endungsgruppen, z. B.
      „3. Deklination“ oder „Imperfekt, a-Konjugation“, gefiltert nach der Zeitleiste. Sie
      stehen vor der ersten Unit und haben die Wortart „Endungen“. Eine
      markierte Gruppe steht in der Liste unter dem neuen Feld `ending_groups`; ältere
      Listen ohne Feld haben keine.
    - Im Beutel der Runde ist jede Zelle einer markierten Gruppe ein Eintrag wie ein
      Wort: Jede kommt einmal dran, bevor eine wiederkommt.
    - Die Obergrenze aus Punkt 8 gilt dort nicht; den Anteil bestimmt die Auswahl. Eine
      Liste nur mit „Präsens, a-Konjugation“ spielt nur Endungen.
    - Trägerwörter kommen zuerst aus den Wörtern der Liste, sonst nach Punkt 6.
    - Der Richtungsfilter zählt Endungen zu „Deutsch gefragt“ (`from_de`), wie die
      Formen: gefragt ist die lateinische Form.
    - Ausgeschriebene Formen unregelmäßiger Wörter (*esse* → *este*) kommen mit ihrem Wort,
      aber nur, wenn die Liste eine Endungsgruppe derselben Tabelle markiert hat; ohne
      Endungen fragt sie nur Übersetzungen und Grundformen. Ebenso zählt die Abfragewahl
      der Karte sie zu Deklination bzw. Konjugation, nicht zu den Grundformen.

## Folgen

- Keine neue Pack-Kategorie. Neu sind der `task_type` `ending` mit dem Feld `ending_table`
  (`game`-Pack) und die Formtypen je Zelle (Latein-Pack); beide heben `min_app_version`.
- Die Ausnahmen der vorhandenen Latein-Lexeme sind von Hand ausgeschrieben. Ein Test prüft,
  dass jedes regelmäßige Nomen und Verb des Katalogs eine Klasse findet. *dare* und seine
  Komposita sind a-Konjugation mit kurzem *a* (*damus*, *dabam*), lang nur in *dās* und *dā*.
- Ein Nomen, das jetzt `irregular` bekommt, verliert seine Meisterung, bis seine Formen
  sitzen. Bei *domus* oder *vīs* kann eine Festungsstufe sinken (wie in ADR 0009).
- Die Spur bleibt, wie sie ist: `lex` ist die Endungs-Id (`ending:la:<zelle>`), kein
  Lehrbuchinhalt. Das Trägerwort steht nicht in der Spur; „Melden“ meldet es.
- `Lexeme.language_of_learnable` kennt die neue Id ohne Lexem.
- Handbuch: Endungen in der Statistik und auf der Karte (Kapitel 12), die Abfragewahl und
  „Für eine Arbeit üben“ in Kapitel 10.

## Offen

- Ob eine Endung beim ersten Auftritt die Lösung zeigt (ADR 0027 Punkt 1). Vorerst nein;
  wenn, dann nicht innerhalb von `INTRODUCTIONS_PER_WAVE`, sonst verdrängen am Anfang
  rund 100 neue Endungen jede neue Vokabel.
- Wert von `ENDING_SHARE` nach den ersten Spuren.

## Nicht gebaut

- Formen erkennen (*amīcīs* → „Dat./Abl. Pl.“): als zweite Aufgabe auf derselben Einheit
  möglich, später.
- Ein Tabellen-Boss für Latein, der eine ganze Tabelle am Stück verlangt.
- Futur, Futur II, Passiv, Adjektive und Pronomen, Wortgruppen
  (*cum amīcō*, Übereinstimmung von Adjektiv und Nomen).
- Endungen für Englisch; im Französischen alles außer dem Präsens der -er-Verben
  (Nachtrag 2).

## Nachtrag 1 (2026-12-01): Plusquamperfekt und feinere Abfragewahl

Ein Spieler wollte auf der Karte eine Lektion wählen und dort nur Imperfekt und
Plusquamperfekt üben. Die Wahl „Deklinationen / Konjugationen“ war dafür zu grob, und das
Plusquamperfekt fehlte.

1. **Plusquamperfekt** (`pqp`): Perfektstamm + *-eram, -erās, -erat, -erāmus, -erātis,
   -erant*, für alle Klassen gleich, wie das Perfekt (`LatinMorphology.PERFECT_TABLES`).
   Sechs Lerneinheiten (`pqp.1sg` … `pqp.3pl`); die 1. Person wird gefragt, weil die
   Aufgabe nur das Perfekt zeigt. Eingeführt mit dem Perfekt des Trägerworts (Punkt 9),
   eine eigene Zeitleiste gibt es weiter nicht. Neue `task_definition`
   `def.ending.la_pqp`; eine ältere App findet für die Tabelle keine Träger und überspringt
   sie, `min_app_version` bleibt.
2. **Abfragewahl je Teil** (Punkt 10): „Alles ▾“ zeigt Grundformen, darunter die
   Deklinationen je Gruppe (a, o, 3., u, e) und die Konjugation je Zeit (Präsens,
   Imperfekt, Perfekt, Plusquamperfekt, Imperativ), mit Zwischenüberschriften. Der Teil
   einer Endung ist `LatinMorphology.content_part`. Eine ausgeschriebene Zelle eines
   unregelmäßigen Nomens kommt, sobald eine Deklinationsgruppe gewählt ist, eine
   Konjugationszelle mit ihrer Zeit.
3. Was das Level nicht trägt (Perfekt vor seiner Lektion), ist in der Wahl gesperrt. Bleibt
   von der Wahl im Level nichts, ist „Spielen“ gesperrt und der Hinweis sagt warum.

## Nachtrag 2 (2026-12-01): Französisches Präsens und Abfragewahl in jeder Sprache

Damit die Karte in jedem Buch gleich funktioniert, gibt es die Abfragewahl auch für
Englisch und Französisch, und Französisch bekommt Endungen.

1. **Präsens der regelmäßigen -er-Verben** (`FrenchMorphology`, dieselbe Schnittstelle wie
   `LatinMorphology`, `Endings.morphology`): eine Klasse `er`, sechs Lerneinheiten
   `pres.er.1sg` … `pres.er.3pl`, Id `ending:fr:<einheit>`. Die Regel kennt *-ger*
   (*jugeons*), *-cer* (*commençons*) und *é* → *è* vor stummer Endung (*préfère*). Kein
   Träger ist, was sie nicht sicher bildet: *aller*, *-yer*, *e* vor einem Konsonanten
   (*lever* → *lève*, aber *appeler* → *appelle*), reflexive Verben und Wendungen aus
   mehreren Wörtern. Platzhalter und Präpositionen im Lemma (*pardonner (à qn)*) zählen
   nicht. Eine Aufgabe zeigt „parler (à qn) → Präsens, nous“; getippt wird die Form mit oder
   ohne Subjekt, wie bei den Formen der unregelmäßigen Verben (ADR 0008 Punkt 7). Ein Verb,
   das sein Präsens ausgeschrieben trägt, ist kein Träger (Punkt 4). ADR 0008 bleibt: Ein
   regelmäßiges Verb bekommt keine Formen, es trägt nur Endungen.
2. **Abfragewahl je Sprache** (`WaveGenerator.CONTENT_PARTS`): Französisch Vokabeln,
   Präsens, Passé composé, Conditionnel; Englisch Vokabeln, Simple Past, Past Participle.
   Eine Formaufgabe gehört zu ihrer Zeit (`WaveGenerator.content_of`); das Präsens umfasst
   die ausgeschriebenen Formen der unregelmäßigen Verben und die Endungen. Was ein Level
   hat, rechnet `WaveGenerator.content_present` aus seinen Kandidaten; die Wahl steht, wo es
   mehr als eine Art Aufgaben gibt.
3. **Die Wahl gilt je Buch** (`RunRequest.want_content(book, …)`) und ist anfangs leer, also
   alles. Vorher galt eine Wahl ohne Grundformen auch in einem Buch ohne Endungen, und der
   Pool war leer.
4. Tabellen (`EndingTable`, Buchkarte, Statistik) und „Für eine Arbeit üben“ nehmen die
   Morphologie der Sprache; eine Auswahl über zwei Sprachen zeigt die mit den meisten
   Endungen (`Endings.main_language`). Neue `task_definition` `def.ending.fr_pres`; eine
   ältere App findet für Französisch keine Träger, `min_app_version` bleibt.

## Nachtrag 3 (2026-12-01): „Meistern“ in der Abfragewahl

Eine ausgeschriebene Zelle zählt zu ihrer Tabelle (Punkt 4, Nachtrag 1), die Meisterung
eines unregelmäßigen Worts verlangt sie aber (ADR 0009). Wer nur Grundformen wählt oder eine
Testliste ohne Endungsgruppe übt, bekommt die fehlenden Formen nie gestellt, und der Ring
bleibt offen.

1. **„Meistern“** (`WaveGenerator.CONTENT_MASTER`) steht als eigener Eintrag über den Teilen
   der Abfragewahl und allein (`CheckMenu`, `alone`). Der Pool bekommt dann
   `learnable_ids`: genau die Aufgaben, die den Wörtern des Levels bis zur Meisterung fehlen
   (`RunRequest.missing_ids`, je Wort `PlayerProgress.missing_for_mastery`, dieselbe Regel
   wie `mastered_lexemes`), dazu die offenen Aufgaben gewählter Boni. Endungen gehören zu
   keinem Wort und kommen nicht.
2. Gerechnet wird je Welle (`RunRequest.task_pool`). Fehlt nichts mehr, spielt der Pool
   alles. Wird im Lauf das Letzte gemeistert, feiert eine Plakette; am Wellenende stellt die
   Wahl des Buchs auf alles zurück, und die Wellenstatistik sagt es.
3. Ist im Level alles gemeistert, ist „Meistern“ gesperrt.
