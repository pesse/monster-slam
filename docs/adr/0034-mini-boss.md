# ADR 0034 — Mini-Boss: ein Wort, das in seine Formen zerspringt

Status: **Angenommen** · Datum: 2026-12-01 · ergänzt ADR 0009, 0018, 0027 · Issue #49

## Kontext

Formaufgaben (Past Participle, französische Konjugation, lateinische Stammformen) kommen
im Wellenkampf einzeln, wie jede Vokabel, und meist weit weg von ihrer Grundform. Dass
sie zum selben Wort gehören, sieht das Kind nicht. Dazu fehlt dem Wellenkampf ein Höhepunkt
zwischen dem Anfang und dem Bosskampf auf der Karte.

## Entscheidung

1. **Wann.** Jede fünfte Welle (`MiniBoss.EVERY`) gehört einem Mini-Boss allein: keine
   gewöhnlichen Monster, er kommt nach dem üblichen ersten Abstand. Er zählt zum Soll der
   Welle. (Geändert mit ADR 0041; vorher kam er als letzter Spawn einer gewöhnlichen Welle.)
2. **Welches Wort.** Eines mit einer Übersetzung und mindestens zwei Formaufgaben im Pool
   des Laufs (`MiniBoss.choose`), gewählt in der Reihenfolge von `WaveGenerator.listing()`,
   also nach demselben Bedarf wie jeder Spawn (ADR 0018). Der Boss fragt die Übersetzung,
   lieber aus dem Deutschen, dann ist die Lösung die Grundform. Ein Wort, dessen
   Übersetzung die Lösung auf dem Schild trüge (ADR 0027), kommt nur ohne Alternative.
   Gibt der Pool keins her (Expertenmodus ohne Übersetzungen, Wörter ohne Formen), gibt es
   keinen Boss, und die Welle bleibt, wie sie war.
3. **Zerspringen.** Wer den Boss trifft, sprengt ihn: an seiner Stelle stehen höchstens
   vier Splitter (`MAX_SPLITS`), je eine Formaufgabe desselben Worts. Sie landen
   mindestens 12 m vor der Mauer, damit Zeit zum Tippen bleibt. Erledigt ihn etwas anderes
   (Donnerschlag) oder erreicht er die Festung, kommen keine Splitter.
4. **Ein Maß.** Tempo, Punkte und Erfahrung von Boss und Splittern kommen aus `t - c` ihrer
   Aufgaben, gerechnet zu Wellenbeginn. Der Boss bekommt keinen Bonus: er bringt mit seinen
   Splittern bis zu fünf Monster ein. Eigen sind nur zwei Faktoren, die keine Schwierigkeit
   messen: Er läuft mit 60 % seines Tempos (`PACE`), damit nach dem Treffer Weg bleibt, und
   macht doppelten Schaden (`DAMAGE_FACTOR`), wie `wave_damage_scale` nur am Schaden.
5. **Rasten.** Die Welle gehört ihm auch nach dem Rasten (ADR 0020): Ist er noch nicht
   besiegt, kommt er in der fortgesetzten Welle wieder, mit Ankündigung, und zwar mit
   demselben Wort, solange es noch in den Pool passt, sonst mit einem anderen. Die offene
   Welle merkt sich dafür Art und Wort (`open_wave` → `mini_boss`). Besiegt ist der
   Formen-Boss, sobald er zersprungen ist; übrige Splitter kommen als gewöhnliche Monster.
   Gibt der Pool keinen Boss mehr her, kommen die offenen Aufgaben als gewöhnliche Monster.
6. **Ankündigung und Bild.** Bevor er erscheint, kündigt er sich an: Wappen und Band
   „Ein Mini-Boss naht!“ oben über dem Feld (`MiniBossBanner`), Grollen und sein Zeichen
   (`BossAura`, karminroter Kreis mit Glut) am Spawnpunkt; 2,5 s später
   (`ANNOUNCE_LEAD`, so lange steht auch das Band) kommt er daraus hervor, das Zeichen läuft
   unter ihm mit. Sein Schild trägt über dem Wort die Zeile „☠ Mini-Boss“. Der Rand bleibt
   die Wortart. Eigenes Modell `monster.mini_boss` im `game`-Pack, groß gezogen. Fehlt der Eintrag (älterer Pack), steht das gewöhnliche Modell
   1,3-fach da. Der Kopf bleibt unter 7 m (`first_person_test`). Das Wachkatapult holt
   den Boss nicht.
7. **Spur.** Boss und Splitter tragen `mini` (`boss`/`split`) an ihrer `spawn`-Zeile; das
   Feld geht über `TraceSanitizer` mit hinaus.

## Folgen

- Formen kommen gebündelt mit ihrer Grundform; der Lernstand jeder Aufgabe zählt wie sonst.
- Kein neues Pack-Feld: ein älterer Client kennt den Monster-Eintrag nicht und nutzt ihn nie.
- Nicht gebaut: Mini-Boss in der Testvorbereitung mit eigener Regel, Splitter, die
  nacheinander statt zugleich erscheinen.
