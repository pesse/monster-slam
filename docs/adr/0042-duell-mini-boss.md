# ADR 0042 — Duell-Mini-Boss: Schlagabtausch mit dem Skelett-Champion

Status: **Angenommen** · Datum: 2026-12-22 · ergänzt ADR 0034, 0041 · baut auf ADR 0008, 0018, 0020

## Kontext

Formen-Boss (ADR 0034) und Lückentext-Golem (ADR 0041) laufen im Iso-Bild. Ein Mini-Boss, der
das Tempo eines Quicktime-Events hat, fehlt: kurze Schlagabtausche, nahe Kamera, wenige
Sekunden je Entscheidung. Die Werkbank `battle_theme_lab -- --duel` hat gezeigt, dass das im
3D-Kampf trägt: Karten in den Ecken, Ausweichen in die Richtung der Karte, Zeitlupe beim
Tippen, ein eigenes Schwert in der Ich-Sicht.

Unter Zeitdruck aus vier Karten zu wählen ist Erkennen, nicht Abrufen. Deshalb fragt das
Duell in der Verteidigung mit Karten und im Angriff getippt.

## Entscheidung

1. **Wann.** Dritte Art neben Formen und Lückentext in `ClozeBoss.pick_kind` (Kürzel `duel`),
   zufällig, nie zweimal nacheinander, nur aus den Arten, die der Pool hergibt und die das
   Profil gewählt hat (ADR 0043). Nur im Wellenkampf: Der Wehrgang hat bewusst keinen
   Zeitdruck (ADR 0035), und die Testvorbereitung hat keinen Mini-Boss.

2. **Ablauf.** Der Champion hat drei Leben (`DuelStage.HP`). Eine Runde ist eine Verteidigung
   und ein Angriff:
   - **Verteidigung:** Er holt aus, die Frage steht im Wortschild, vier Karten stehen in den
     Ecken neben ihm, der Ring zählt herunter. Tasten 1–4 oder ein Klick wählen. Richtig weicht
     die Kamera in die Richtung der Karte aus, falsch oder zu spät trifft der Hieb.
   - **Angriff:** Die Antwort wird getippt und mit Enter abgeschickt, in Zeitlupe
     (`SlowMotion`), während die Kamera auf ihn zustürmt. Richtig trifft das Schwert und nimmt
     ein Leben, falsch oder zu spät fängt sein Schild den Hieb.
   - Das Duell endet erst, wenn er kein Leben mehr hat: Er bricht zusammen und zerplatzt.
     Einen Rückzug nach einer Zahl von Runden gibt es nicht. Fällt die Festung, endet die Welle
     verloren.

3. **Aufgaben.** Aus der Liste des Laufs zu Wellenbeginn (`WaveGenerator.listing()`,
   ADR 0018), nach demselben Bedarf wie jeder Spawn, Runde für Runde der Reihe nach
   (`DuelBoss.next_task`). Erst wenn die Liste durch ist, kommt eine Aufgabe wieder, nie zwei
   Runden nacheinander dieselbe. Der Plan einer Aufgabe wird beim Stellen gerechnet, so folgt
   er dem Lernstand der vorigen Runden.
   - **Verteidigung:** Formaufgaben (`definition.requires_form`). Die drei falschen Karten sind
     andere Formen desselben Worts und seine Grundform, aufgefüllt mit derselben Form anderer
     Wörter des Pools; keine Karte steht in `accepted`, keine doppelt. Gibt der Pool zu wenige
     Formaufgaben her, kommt die Übersetzung aus dem Deutschen mit Wörtern derselben Wortart
     als falschen Karten.
   - **Angriff:** Übersetzungen aus dem Deutschen.
   - Aufgaben, die noch nicht eingeführt sind (Lösung auf dem Schild, ADR 0027), kommen nur,
     wenn es ohne sie nicht reicht, und dann hinten.
   - Gibt der Pool nicht mindestens zwei Verteidigungen und zwei Angriffe her, gibt es kein
     Duell (`DuelBoss.MIN_TASKS`).

4. **Ein Maß: die Zeit aus dem Tempo.** Jede Aufgabe bekommt ihren Plan (`WaveGenerator.plan`).
   Das Zeitfenster ist die Grundzeit geteilt durch das relative Tempo des Plans:
   `DuelBoss.BASE_PICK` (6 s) bzw. `BASE_TYPE` (9 s) × `REFERENCE_SPEED / speed`. Schwer und
   unsicher heißt mehr Zeit, lange Antworten ebenso; kein eigenes Maß. Der Ring zählt in
   Echtzeit, auch in der Zeitlupe.

5. **Buchung je Antwort, sofort.**
   - Richtig zählt wie ein besiegtes Monster: Punkte und Erfahrung aus dem Plan.
   - Eine falsche Verteidigung zählt wie ein durchgelassenes: ihr Schaden an der Festung.
   - Ein falscher Angriff kostet nichts und bringt nichts: der Schild fängt ihn.
   Im Soll der Welle zählt der Champion als ein Monster; erschienen ist er, wenn er fällt.

6. **Lernstand.** Jede gestellte Aufgabe zählt, richtig wie falsch, mit ihrer Antwortzeit.
   Eine richtig gewählte Karte bringt den halben Zuwachs an Sicherheit
   (`PlayerProgress.record(…, gain_factor)`, `DuelBoss.PICK_GAIN` 0,5): Erkennen ist leichter
   als Abrufen, der Zeitdruck gleicht das nur zum Teil aus. Eine falsche Karte zählt wie jeder
   Fehler. Eine neue Meisterung feiert nach dem Duell.

7. **Bild.**
   - Ankündigung wie ADR 0034, Punkt 6 (Band, Grollen, Zeichen). Danach fliegt die Kamera von
     der Kampfkamera (Iso-Bild oder Ich-Sicht) auf Augenhöhe an ihn heran und nach dem Duell
     dorthin zurück. Das eigene Schwert wird erst nach der Landung gezogen.
   - Das Modell gehört zum Duell (`DuelStage`), kein Eintrag im `game`-Pack: `Skeleton_Warrior`,
     1,4-fach, mit Langschwert und Rundschild aus `ModelForge`.
   - Er ist kein Ziel (wie der Golem, ADR 0041, Punkt 4): kein Zauber, Pfeil oder Katapult
     trifft ihn.
   - Das HUD des Duells ist eine eigene Szene (`duel_hud.tscn`). Die Kopfleiste des Kampfs
     bleibt stehen, mit Festung, Welle und Gold; der Balken des Champions steht darunter.
     Antwortfeld, Zauber, Wortarten-Legende, Zeitraffer- und Ansichtsknopf treten zurück.
   - Ein eigenes Schwert mit Arm vor der Kamera, Schwungspur nur bei einem Treffer.
   - Schwerthieb und Schild sind bis zur Nahkampf-Bibliothek von KayKit nachgebaut (`Chop`,
     gedrehte Armknochen).
   - Modell, Schwert, Karten und Spur zeigt der Kampf hinter dem Schleier einmal (`FxWarmup`).

8. **Eingabe.** Solange das Duell läuft, sind Ziffern Karten, keine Zauber; die Ansicht ist zu.
   Esc fragt wie überall „Rasten?“ (ADR 0040), die Pause hält wie überall an; der Ring steht
   dabei.

9. **Rasten und Zeitraffer.** Gebuchte Antworten bleiben gebucht. Die fortgesetzte Welle bringt
   den Champion wieder, mit den Leben, die er beim Rasten hatte (`open_wave` → `mini_boss`),
   und der Liste von dort an (ADR 0034, Punkt 5). Besiegt ist er erst mit dem letzten Leben.
   Im Zeitraffer gibt es kein Duell: Er gilt als erschienen, nichts wird gebucht.

10. **Spur.** Signal `EventBus.duel_answered(learnable_id, phase, correct, chosen, typed,
    duration_ms)`; `TraceLog` schreibt eine Zeile `duel` mit Aufgabe, Phase (`pick`/`type`),
    richtig, gewählter Karte, Getipptem und Dauer. Dazu `duel_ended(rounds)` mit einer
    Zeile `duel_end`. `TraceSanitizer` lässt alles hinaus außer dem Getippten.

## Bewusst nicht

- **Keine erfundenen Fehlformen** (*goed*, *wented*) als falsche Karten, und kein
  `confused_with` der Vokabeln. Beides kann später die falschen Karten schärfen.
- **Kein Duell im Wehrgang** und keines in der Testvorbereitung.
- **Keine Figur** des Spielers: Die Ich-Sicht zeigt nur Arm und Schwert.

## Folgen

- Neu: `DuelBoss` (Aufgabenfolge, Karten, Zeitfenster; statisch und getestet) und `DuelStage`
  (Bild, Kamera, Eingabe; aus der Werkbank übernommen) mit `duel_hud.tscn`.
- Die Werkbank `--duel` bleibt und spielt den Ablauf mit Beispielfragen; `--fight --duel`
  zeigt ihn im Wellenkampf mit Aufgaben aus dem Pool, ohne zu buchen.
- Kommt die Nahkampf-Bibliothek von KayKit dazu, ersetzt sie `Chop` und die gedrehten Knochen.
