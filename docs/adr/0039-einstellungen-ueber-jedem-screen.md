# ADR 0039 — Die Einstellungen über jedem Screen

Status: **angenommen** · Datum: 2026-12-16

## Kontext

Die Einstellungen gab es nur im Hauptmenü. Wer mitten im Kampf leiser stellen oder die Zeit
beim Tippen anhalten wollte, musste den Kampf verlassen (Issue #87). Boss, Schreib-Boss und
Wehrgang haben keine Pause, der Wellenkampf hat mehrere, die den Baum selbst anhalten und
wieder freigeben (Spieler, „Rasten?“, Meister-Feier, Schreibweise).

## Entscheidung

1. **Ein Autoload statt eines Fensters je Screen.** `SettingsOverlay` hält F10, Ebene (105,
   unter Handbuch und Hinweisen) und Rückgabe an einer Stelle. Ein Screen meldet sich an und
   nennt die Augenblicke, in denen es nicht geht.
2. **Das Fenster setzt die Pause nicht fort, sondern legt sie zurück.** Es merkt sich
   `paused` und stellt genau diesen Wert wieder her. `_toggle_pause` des Wellenkampfs ist
   dafür ungeeignet: es nimmt die Eingabe weg und zeigt seinen Schleier. Während einer Feier,
   die den Baum selbst freigibt, öffnet es nicht.
3. **Eingaben werden abgeschaltet, nicht abgefangen.** Die Kämpfe lesen Esc und Enter in
   `_input`, also vor jedem Fenster. Wer nur im Fenster schluckt, hängt an der Reihenfolge im
   Baum. Deshalb verliert jeder Knoten des Screens seine Eingabewege und den Fokus und bekommt
   sie beim Schließen zurück. Oberflächen, die trotz Pause laufen, stehen in einem Lauf mit;
   HTTP-Dienste laufen weiter, damit eine Bewertung nicht am Zeitlimit scheitert.
4. **Der Baum steht nur in einem Lauf.** Auf Karten und im Menü liefe sonst die Musik
   gedämpft, und die Kulisse stünde.
5. **Im Lauf sind Zurücksetzen und Laden gesperrt.** Beides tauscht den Lernstand unter der
   laufenden Welle aus, den sie an ihrer Grenze wieder speichert (ADR 0024). „Sichern…“
   speichert dort nicht, sondern gibt die letzte Sicherung heraus.

## Folgen

- Ein neuer Screen braucht `SettingsOverlay.attach` und ein Zahnrad
  (`tests/settings_overlay_test.gd`).
- Ein Kampf-Timer ohne `process_always = false` liefe hinter dem Fenster weiter.
- Im Wellenkampf ist das Zahnrad nur in der Pause und im Abschluss zu sehen, weil die
  Kopfleiste voll ist. F10 geht immer.
