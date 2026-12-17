# 7. Abbrechen mit Escape

Mit **Escape** kommst du während einer Welle zurück zum Start-Screen. Hast du in der Welle
schon ein Monster erledigt oder durchgelassen, fragt das Spiel erst: „Kampf verlassen?“ Ist
das Eingabefeld gerade offen, schließt das erste Escape nur das Feld, erst das zweite bricht ab.

- Die angefangene Welle zählt nicht: es gibt keine Auflösung, keine Statistik und keine
  Schatzkiste.
- Auch die Erfahrung und das Gold aus der angefangenen Welle zählen nicht. Gespeichert
  wird erst am Ende einer Welle ([Kapitel 23](23-spielstand-und-sicherungen.md)).
- Nach dem Ende einer Welle führen die Knöpfe weiter (oder Enter). Escape geht dort ohne
  Rückfrage zurück, nur nach einer gewonnenen Welle auf der Karte ist es ohne Wirkung.
- Läuft „Schnell auflösen“, tut Escape nichts: der Wellenabschluss kommt gleich.

**Rasten auf der Karte.** Spielst du ein Level von der Landkarte und hast schon eine
Welle geräumt, bricht Escape nicht ab. Das Spiel fragt: „Rasten?“ Der Kampf hält dabei an.

- **„Rasten“** speichert deinen Lauf mitten in der Welle. Alles, was du in der Welle
  schon geschafft hast, bleibt: Lernstand, Erfahrung, Punkte und verbrauchte Zauber. Setzt
  du den Lauf auf der Karte fort ([Kapitel 10](10-festung.md#rasten-und-weiterspielen)),
  geht dieselbe Welle mit den übrigen Monstern weiter. Monster, die gerade auf dem Feld
  standen, kommen dann neu.
- **Enter** oder ein zweites **Escape** heißt „Weiterspielen“, der Kampf läuft weiter.
- Ist das letzte Monster schon erledigt oder läuft „Schnell auflösen“, tut Escape nichts:
  der Wellenabschluss kommt gleich, und dort kannst du rasten.
- In der ersten Welle, im Expertenmodus und beim Üben für einen Test wird nicht gerastet:
  dort fragt Escape „Kampf verlassen?“ wie oben beschrieben.
- Auch Escape in der Pause stellt diese Frage.
- In der Pause steht „Rasten“ als Knopf unter „Weiter“, schon in der ersten Welle. Er
  rastet ohne Rückfrage. Im Expertenmodus und beim Üben für einen Test fehlt er.
- Auf dem Wehrgang ([Kapitel 25](25-wehrgang.md)) ist es genauso: beim Fortsetzen stehen
  die übrigen Skelette mit neuen Fragen auf dem Feld.

---

← [6. „Schnell auflösen“](06-schnell-aufloesen.md) · [Inhalt](README.md) · [8. Der Wellenabschluss](08-wellenabschluss.md) →
