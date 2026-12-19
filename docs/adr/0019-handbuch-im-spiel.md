# ADR 0019 — Das Handbuch im Spiel

Status: **angenommen** · Datum: 2026-10-06

## Kontext

Das Handbuch (`docs/handbuch/`, je Kapitel eine Datei) erklärt, was im Spiel passiert und
warum, am ausführlichsten, wann ein Wort gemeistert ist und wann es wiederkommt
(Kapitel 18). Gelesen wurde es nur auf GitHub. Wer im Spiel über „Heute fällig: 0“
stolpert, sucht die Erklärung dort nicht. Die Hinweise am Zeiger (`Hints`) tragen einen
Satz, keine Tabelle mit Beispielen.

## Entscheidung

1. **Dieselben Dateien, keine zweite Fassung.** Die Markdown-Kapitel kommen über den
   `include_filter` der Export-Presets (`docs/handbuch/*.md`) in die EXE. `docs/` steht
   dafür nicht mehr im `exclude_filter`. Der Ordner enthält nur Markdown, und das ist keine
   Ressource: Godot exportiert es nur, was der Include-Filter nennt. Die übrigen Docs
   bleiben draußen. Gelesen wird zur Laufzeit (`Handbook.read`), das Inhaltsverzeichnis ist
   die Liste unter „## Inhalt“ in `README.md`.

2. **Gegliedert in Blöcke, nicht als ein BBCode-Text** (`Handbook.blocks`). Überschriften
   sind Labels mit eigener Variation (`HandbookTitle`/`HandbookHeading`/
   `HandbookSubheading`). Ein Listenpunkt ist eine Zeile aus Marker und Text mit hängendem
   Einzug. BBCode-`[ol]` kann keinen Folgeabsatz im selben Punkt und keine Startnummer.
   Tabellen und Zeichen (fett, kursiv, Code, Links) macht das RichTextLabel,
   `MarkdownToBbcode.inline`. Unterstützt ist, was das Handbuch benutzt. Ab der ersten
   Linie (`---`) ist Schluss, denn darunter steht die Blätterzeile für GitHub.

3. **Ein Fenster über allem** (`Handbook.open(datei, abschnitt)`): eine eigene
   `CanvasLayer` (110, unter `Hints` 128) direkt unter der Wurzel. So öffnet es aus dem
   Menü, aus einem anderen Fenster und von einer Karte, ohne dass der Screen darunter
   etwas davon weiß. Ist es offen, blättert ein zweiter Aufruf darin. Links stehen die
   Kapitel, rechts die Seite. ↑/↓ wechselt das Kapitel, Bild↑/↓ blättert, Esc oder F1
   schließt. Links zwischen Kapiteln (auch mit `#anker`) bleiben im Fenster, Webseiten
   öffnet der Browser.

4. **Absprünge sind wichtiger als der Einstieg.** Der Einstieg im Startmenü ist ein Symbol
   links neben „Eigene Runde – Expertenmodus“, kein voller Knopf. Wo etwas erklärt werden
   will, steht ein „?“ (`HandbookLink`, `scenes/ui/handbook_link.tscn`) mit Kapitel und
   Überschrift, und zwar:
   - im Titelband der Fenster (Statistik und Einstellungen je nach offenem Reiter);
   - auf Buch- und Gebietskarte;
   - in „Runde vorbereiten“;
   - in der Statistik klein neben „Heute fällig“, „Gemeisterte Aufgaben“, „Nach Unit“ und
     dem Aufgaben-Reiter, die direkt in Kapitel 18 springen.

   F1 öffnet den obersten sichtbaren Absprung. Die kleinen im Inhalt hören nicht darauf
   (`answers_f1 = false`), sonst gewönnen sie gegen den des Fensters.

5. **Der Abschnitt ist die Überschrift, wie sie im Kapitel steht**, und wird wie auf GitHub
   zum Anker (`Handbook.anchor`). `tests/handbook_test.gd` prüft jedes Ziel in jeder
   Szene, die Reiter-Abschnitte im Code und jeden Link im Handbuch. Wer eine Überschrift
   umbenennt, erfährt dort, welches „?“ daran hängt.

## Folgen

- Das Handbuch ist ein Teil der Oberfläche. Ein Kapitel, das etwas Falsches sagt, sagt es
  jetzt auch im Spiel. Ein neues Kapitel kommt in die Liste unter „## Inhalt“, sonst ist
  es im Spiel nicht erreichbar (der Test meldet es).
- Markdown, das der Parser nicht kennt (Bilder, Zitate, Code-Blöcke), bliebe als Zeichen
  stehen. Der Test fängt die häufigsten Reste ab. Wer so etwas ins Handbuch schreibt,
  erweitert zuerst `Handbook.blocks`.
- Im Kampf gibt es keinen Absprung: im HUD stehen keine Hinweise, und die Pause hat noch
  keinen Platz dafür. F1 tut dort nichts.

## Nachtrag 2026-12-19: Fassungen aus denselben Kapiteln

Die Browser-Fassung nur mit ISTQB (Feature `istqb_web`) zeigt ein eigenes Handbuch, ohne ein
Kapitel doppelt zu führen:

1. **Die Startseite wählt.** `docs/handbuch/ISTQB.md` hat eine eigene Einleitung und unter
   „## Inhalt“ ihre Auswahl und Reihenfolge der Kapitel. Die Nummer eines Kapitels ist seine
   Stelle in dieser Liste, wie in `README.md`.
2. **Umgeschrieben wird beim Lesen** (`Handbook.page`, `HandbookEdition`), nicht beim
   Export: Der Titel „# 8. Der Wehrgang“ wird „# 3. Der Wehrgang“, ein Verweis
   „[Kapitel 18](…)“ bekommt die neue Nummer. Ein Verweis auf ein Kapitel außerhalb der
   Auswahl zeigt dessen Titel und öffnet es weiter, nur ohne Knopf in der Kapitelliste.
3. **Stellen für eine Fassung** stehen als Kommentar im Kapitel, auf GitHub unsichtbar:
   `<!-- nur istqb: … -->` zeigt nur die ISTQB-Fassung, `<!-- ohne istqb -->` …
   `<!-- /ohne istqb -->` fehlt dort. Ein Kommentar auf eigener Zeile nimmt seinen
   Zeilenumbruch mit, einer mitten in der Zeile nicht.
4. **Im ganzen Handbuch stehen die Nummern in den Dateien**, damit GitHub sie zeigt: Titel,
   Verweise und Blätterzeile folgen der Stelle in `README.md`. Nach einer neuen Reihenfolge
   schreibt `tools/handbook/renumber.py` sie neu, `tests/handbook_test.gd` meldet Abweichungen.
   Die Nummer im Dateinamen ist nur die Reihenfolge, in der die Kapitel entstanden sind;
   die „?“ der Szenen zeigen auf Dateinamen und bleiben deshalb gültig.
5. **Gegliedert ist nach Kampfformen**: Einstieg, Kämpfen,
   Fortschritt, Einstellungen und Technik. Was Wellenkampf und Wehrgang gemeinsam haben
   (Pause, Rasten, Abschluss), steht einmal und nennt die Unterschiede; das Kapitel der
   Kampfform beschreibt nur, was nur dort gilt.

Folgen: Ein Kapitel, das beide betrifft, wird einmal geschrieben. Verweise auf andere Kapitel
stehen immer als Link „[Kapitel N](datei.md)“, nie als bloßer Text, sonst stimmt die Nummer in
der anderen Fassung nicht (`tests/handbook_edition_test.gd`). Ein Kapitel, das der
ISTQB-Spieler braucht, kommt auch in die Liste von `ISTQB.md`.
