# Pack-Container-Format v1

Vertrag zwischen drei Implementierungen:

| Rolle | Ort |
|---|---|
| Erzeuger | `tools/packs/build_packs.py` (Python) |
| Prüfer / Referenz | `tools/packs/verify_pack.py` (Python) |
| Verbraucher | `src/content/pack_crypto.gd` (GDScript) |

Eine Änderung hier ist eine Änderung an **allen drei** Stellen und braucht eine neue
Formatversion. Warum es die Packs überhaupt gibt: `docs/adr/0001-app-und-content-update.md`.

## Offene Packs

Ein gewöhnliches ZIP mit content-relativen Pfaden (`lexemes/en_access2_unit6.json`). Keine Hülle,
keine Kopfdaten. Der erste Pfadabschnitt muss eine Content-Kategorie sein — geprüft beim
Bauen (`check_paths`) und noch einmal beim Auspacken
(`PackInstaller.is_allowed_entry`).

Das ZIP ist deterministisch: sortierte Namen, fester Zeitstempel. Damit hängt die
Pack-Version allein am Inhalt und nicht an der Uhrzeit des Builds.

Die Kategorie `maps` trägt Dateien statt Einträge (ADR 0031): je Buch `maps/<book>/` mit
`map.json` und WebPs, genau eine Ebene tief, andere Endungen weist der Installer ab. Sie
fallen aus der Referenzprüfung heraus.

## Begleit-Packs im Index

Ein Pack mit `companion_of: <pack-id>` in `packs.yaml` steht im `index.json` nicht unter
`packs`, sondern unter `companions` (Schema 3) und trägt `companionOf`. Eine ältere App
liest nur `packs` und sieht ihn nicht; die aktuelle holt ihn mit dem Pack, den er begleitet.

## Sprache und Klassenstufe

`language` (`en`, `fr`, `la`) und `grades` (aufsteigende Klassenstufen, z. B. `[9, 10]`) in
`packs.yaml` gehen unverändert in den Index-Eintrag. Die Inhalte-Seite bildet daraus die
Sprachwahl und die Abschnitte je Klassenstufe; ein Pack ohne `language` steht unter
„Weitere“, der Pack `game` über der Sprachwahl. Beide Felder sind optional und ändern nichts
am Laden.

## Ein Pack ist referenz-abgeschlossen

Jede Id, auf die ein Objekt zeigt, liegt **im selben Pack**. Wer nur „Access 2" installiert,
hat „Access 3" nicht; eine Relation von einem Wort aus Access 2 auf ein Lexem von dort
wäre beim Spieler unauflösbar. Die Registry lädt tolerant, der Fehler zeigt sich also nicht,
sondern kostet still eine Aufgabe. Deshalb prüft der Build (`check_references`), fail-closed
und für alle Packs in einem Lauf:

| Objekt | Feld | zeigt auf |
|---|---|---|
| `lexeme_forms` | `lexeme_id` | `lexemes` |
| `lexeme_relations` | `from_lexeme_id`, `to_lexeme_id` | `lexemes` |
| `sentence_lexemes` | `sentence_id` / `lexeme_id` | `sentences` / `lexemes` |
| `waves` | `boss` (optional) | `bosses` |
| `monster_task_rules` | `monster_type` | `monsters` |

Die Tabelle steht als `REFERENCES` im Build; eine neue Kante ist eine Zeile dort und ein
Fall in der Fixture (`tests/tools/pack_references_test.py` prüft, dass beide übereinstimmen).
Eine Referenz über Pack-Grenzen gibt es **nicht, auch nicht als Ausnahme**. Braucht es sie
einmal (etwa `game` → Sprach-Pack), dann als eigenes Konzept mit Abhängigkeit im
`index.json`, nicht als Loch im Gate. Ein Befund ist ein Datenfehler und wird im
Content-Repo repariert.

## Geschützte Packs (`.enc`)

Ein ZIP gleichen Aufbaus, verschlüsselt mit AES-256-CBC und mit HMAC-SHA256 gesichert.

```
Offset  Größe  Feld
	 0      6  Magic "MSPACK"
	 6      1  Formatversion (= 1)
	 7      1  KDF-Kennung (= 1 für PBKDF2-HMAC-SHA256)
	 8      4  Iterationen (uint32, big endian)
	12     16  Salt
	28     32  Verifier
	60     16  IV
	76     32  HMAC-SHA256 über Bytes 0…76 ‖ Ciphertext
   108    ...  Ciphertext (PKCS#7-gefüllt)
```

### Schlüsselableitung

```
master   = PBKDF2-HMAC-SHA256(code, salt, iterationen, dklen = 32)
enc_key  = HMAC-SHA256(master, "monster-slam:enc")
mac_key  = HMAC-SHA256(master, "monster-slam:mac")
verifier = HMAC-SHA256(master, "monster-slam:verify")
```

Drei abgeleitete Werte mit drei Aufgaben:

- **`verifier`** steht im Kopf. Er erlaubt die Prüfung eines eingegebenen Zugangscodes über
  einen Range-Request auf die ersten 108 Bytes — ohne den ganzen Pack zu laden. Das verrät
  einem Angreifer nichts Zusätzliches: wer die Datei hat, könnte einen Rateangriff ebenso
  gegen den MAC fahren. Die Kosten pro Versuch bestimmt allein die Ableitung.
- **`mac_key`** sichert Kopf *und* Ciphertext (Encrypt-then-MAC). Ein veränderter Kopf —
  etwa ein herabgesetzter Iterationswert — lässt die Prüfung scheitern, statt still einen
  schwächeren Schlüssel zu erzwingen. **Der MAC wird vor dem Entschlüsseln geprüft.**
- **`enc_key`** entschlüsselt.

### Reihenfolge der Prüfungen

`verifier` zuerst, dann MAC, dann entschlüsseln. Die Reihenfolge ist eine Entscheidung über
Fehlermeldungen, nicht über Sicherheit: ein falscher Zugangscode lässt beide Prüfungen
scheitern, und „Falscher Zugangscode" ist die Meldung, die er braucht. Als Preis meldet ein
manipulierter Kopf ebenfalls „Falscher Zugangscode" statt „verändert" — die Datei wird in
beiden Fällen abgewiesen (`tests/pack_crypto_test.gd`).

### Parameter

`iterationen = 600000` — die OWASP-Empfehlung für PBKDF2-HMAC-SHA256. In GDScript
**gemessen 938 ms** (Godot 4.7, `Crypto.hmac_digest` in einer Schleife); das ist die
Obergrenze dessen, was beim Entsperren zumutbar ist. Der Wert steht im Kopf und ist damit
später erhöhbar, ohne alte Packs unlesbar zu machen.

`PackCrypto.MAX_ITERATIONS` begrenzt ihn nach oben: der Kopf ist zum Zeitpunkt der
Ableitung noch nicht verifiziert, eine manipulierte Datei könnte die App sonst beliebig
lange rechnen lassen.

## Abweichungen vom Vorbild (dnd-planner)

Beide erzwungen davon, was Godot ohne GDExtension anbietet — mit ihren Folgen:

| dnd-planner | hier | Folge |
|---|---|---|
| AES-256-GCM | AES-256-CBC + HMAC (Encrypt-then-MAC) | Gleiche Zusicherung, ein Feld mehr im Kopf. `AESContext` kennt kein GCM. |
| scrypt | PBKDF2-HMAC-SHA256 | Keine Speicher-Härte. Akzeptiert, weil das Ziel „Lehrbuchmaterial liegt nicht als offener Download herum" ist, nicht Widerstand gegen einen finanzierten Angreifer. |

## Gegenproben

```bash
# Inhalt eines Packs zeigen (offen oder geschützt)
python3 tools/packs/verify_pack.py dist/language-access2.enc --code GEHEIM

# Fixtures für die GDScript-Tests neu bauen
python3 tests/fixtures/packs/make_fixtures.py

# Gates des Builds gegen die Fixture (auch in CI: .github/workflows/packs.yml)
python3 tests/tools/pack_references_test.py
```

`tests/pack_crypto_test.gd` prüft die GDScript-Seite gegen eine mit `build_packs.py`
erzeugte Fixture **und** die Ableitung gegen die Referenzwerte von Pythons
`hashlib.pbkdf2_hmac`. Ein Missverständnis zwischen den drei Implementierungen fällt damit
im Testlauf auf und nicht beim Ausrollen.
