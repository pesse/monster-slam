# ADR 0043 — Mini-Bosse wählen, Siege zählen

Status: **Angenommen** · Datum: 2026-12-22 · ergänzt ADR 0029, 0034, 0041, 0042

## Kontext

Mit dem Duell (ADR 0042) gibt es drei Arten von Mini-Bossen. Nicht jedes Kind mag jede:
Der Lückentext will Ruhe, das Duell Tempo. Bisher kommt die Art zufällig. Und Siege gegen
Mini-Bosse speichert das Spiel nirgends, also kann es sie auch nicht als Erfolge feiern.

## Entscheidung

1. **Wahl je Profil**, für alle Bücher gleich. `UserSettings` speichert die **abgewählten**
   Arten (`mini_boss_off`), damit eine neue Art von selbst dabei ist (`MiniBoss.KINDS`). Der
   Kampf liest die Wahl über `RunRequest.mini_boss_kinds()`, nie direkt (ADR 0006).
   `ClozeBoss.pick_kind` wählt nur unter den gewählten Arten; das Debug-Panel ruft jede. Sind alle aus, kommt keine Mini-Boss-Welle, an ihrer Stelle
   läuft eine gewöhnliche. Das gilt auch für den Golem im Wehrgang.

2. **Ort: das Fenster der Endungen auf der Buchkarte** bekommt oben einen Abschnitt
   „Mini-Bosse“: je Art eine Zeile mit Bild, Name, einem Satz, den Siegen und einem Schalter.
   Gezeigt werden nur die Arten, die das Buch kennen kann: `MiniBoss.kinds_in` prüft die
   Aufgaben des ganzen Buchs mit denselben Bedingungen wie der Kampf (ein Wort mit Formen,
   ein Lückentext, dessen Lücken alle Aufgaben finden, genug Aufgaben fürs Duell). Ein Buch
   ohne Formaufgaben zeigt den Formen-Boss erst, wenn es welche bekommt; in einem Buch mit
   Fachbegriffen steht nur der Golem. Der Knopf steht jetzt in jedem Buch: mit Endungen „◆ Endungen & Mini-Bosse“,
   sonst „◆ Mini-Bosse“; der Titel des Fensters folgt. Eine Änderung gilt ab der nächsten
   Mini-Boss-Welle, auch in einem gerasteten Lauf.

3. **Siege zählen.** Die Siege je Art stehen in der Datei der Erfolge
   (`<profil>_achievements.json`, Feld `mini_wins`), wie die Funde auf der Karte (`secrets`).
   Ihre Summe wächst nur (`SaveGuard.MONOTONIC`, `+mini_wins`); geschrieben wird über den
   `SaveCoordinator` an der Wellengrenze, eine verworfene Welle verliert ihren Sieg. Keine neue
   Profildatei: Spielstand-Kanal und Server bleiben, wie sie sind. Werkbänke zählen nicht.
   Ein Sieg ist:
   - **Formen:** der Boss ist zersprungen und sein letzter Splitter erledigt, besiegt oder
     durchgekommen, und die Festung steht (ADR 0034, Punkt 5);
   - **Lückentext:** der Text ist abgegeben und gebucht, die Festung steht (ADR 0041,
     Punkt 11), im Wellenkampf wie im Wehrgang; im Zeitraffer gibt es keine Abgabe;
   - **Duell:** sein letztes Leben ist genommen (ADR 0042, Punkt 2).
   Neues Signal `EventBus.mini_boss_won(kind, flawless)`; daran hängen Zähler, Erfolge und die
   Spur (`mini_win`).

4. **Erfolge** (ADR 0029), je Art drei sichtbare mit Balken und ein versteckter:
   - 1, 10 und 50 Siege, Fakt `mini_wins_<art>` aus der neuen Datei.
   - Versteckt, ein Moment: Formen ohne einen Splitter durchzulassen, Lückentext mit allen
     Lücken richtig, Duell ohne einen Treffer einzustecken.
   - Je Erfolg ein Bild unter `assets/ui/achievements/icons/` (`achievements_test`), erzeugt
     über den Design-Agenten; die drei Stufen einer Art teilen sich ein Motiv mit steigendem
     Rahmen (Bronze, Silber, Gold), der versteckte hat Diamant. Das Bild der ersten Stufe
     steht auch in der Wahl auf der Buchkarte.
   - Bestehende Profile starten bei null: Frühere Siege stehen nirgends, auch nicht
     vollständig in der Spur.

## Folgen

- Kein neues Pack-Feld, keine neue Profildatei.
- Die Statistik zeigt die neuen Erfolge im Reiter „Erfolge“; einen eigenen Reiter für die
  Siege gibt es nicht.
- Eine vierte Art bringt einen Schalter, einen Zähler-Schlüssel und vier Erfolge mit.
- Die Erfolge kennen die Arten nur aus ihrem eigenen Katalog (`Achievements.mini_kinds`, die
  Einträge mit `mini_wins_…`), nicht aus dem Kampf: `progression` liegt unter `battle`. Ein
  Test hält Katalog und `MiniBoss.KINDS` gleich.
