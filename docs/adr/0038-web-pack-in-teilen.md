# ADR 0038 — Browser-Fassung: der Pack kommt in Teilen

Status: **Angenommen** · Datum: 2026-12-16

## Kontext

In einem Firmennetz startete die Browser-Fassung nicht: Godot meldete eine fehlende
`.pck`, obwohl der Server sie vollständig auslieferte. `index.js` und `index.wasm` (etwa
10 MB übertragen) kamen an. Vermutet wird ein Proxy mit Größengrenze, die 101 MB große
`index.pck` ist die einzige Datei dieser Größe. Godots Meldung lässt die Ursache nicht
erkennen.

## Entscheidung

1. **Teile zu höchstens 8 MB**, also unter dem, was nachweislich durchkommt.
   `tools/web/split_pack.py` zerlegt nach dem Export, `tools/web/shell.html` setzt vor dem
   Start zusammen. Die Engine sieht weiter eine `index.pck`.
2. **Die Endung bleibt `.pck`.** Wer den Typ bewusst sperrt, soll ihn erkennen können; dann
   hilft nur eine Freigabe durch die IT.
3. **Jeder Teil trägt einen Hash im Namen** und wird auf Größe und SHA-256 geprüft. Teile
   zweier Fassungen mischen sich so nicht.
4. **Ein gescheiterter Download wird erklärt**: verständlicher Text, darunter Status,
   `Content-Type`, Bytes und der Anfang der Antwort für die IT.
5. **Nur die Browser-Fassung.** EXE, macOS und Linux behalten ihren Pack.

## Folgen

- Gegen eine Sperre nach Typ oder Inhalt hilft die Aufteilung nicht, die Meldung zeigt sie
  aber.
- `shell.html` ersetzt Godots Standardseite und ist bei einem Godot-Update gegen deren
  neue Fassung zu prüfen.
- Weil die Teile ihren Hash im Namen tragen, dürfen sie unveränderlich ausgeliefert und
  offline gehalten werden (ADR 0041).
