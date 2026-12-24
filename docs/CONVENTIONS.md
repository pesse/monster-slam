# Konventionen

Was für jeden gilt, der am Code arbeitet. Godot 4.7, GDScript, Tests mit gdUnit4.
Architektur und Begründungen: `docs/ARCHITECTURE.md` und `docs/adr/`; Inhalte:
`docs/ADDING_CONTENT.md`; Tests: `docs/TESTING.md`; was der Spieler sieht:
`docs/handbuch/` (je Kapitel eine Datei, `README.md` ist der Inhalt).

## Befehle

**Godot immer über `tools/godot.sh`, nie direkt** (Grund: siehe „Fallen").

```bash
tools/godot.sh --quit-after 60   # Parse-/Ladeprüfung
tools/godot.sh --import          # nötig nach neuen class_name-Dateien, sonst „Identifier not declared"
tools/godot.sh -s res://addons/gdUnit4/bin/GdUnitCmdTool.gd --ignoreHeadlessMode -a res://tests
timeout 14 tools/godot.sh        # längerer Lauf, z. B. um Spawns zu sehen
GODOT_WINDOW=1 tools/godot.sh res://scenes/dev/battle_theme_lab.tscn -- --shoot  # rendert Bilder (headless geht nicht)

# Pack-Zuordnung prüfen (nach jeder neuen Datei unter data/):
python3 tools/packs/build_packs.py --config data/language/packs.yaml \
  --source language=data/language --source game=data --source maps=assets --dry-run

# Soundeffekte gegen das Setting-Profil bewerten (lokal, LAION-CLAP; tools/sound_eval/README.md):
tools/sound_eval/sound-eval batch assets/audio/sfx
tools/sound_eval/sound-eval rank kandidaten/ --effect spell_freeze

# PHP nur im Container:
tools/report/php.sh server/melden/test_endpoint.php

# Windows-EXE → exports/MonsterSlam-<version>.exe, macOS → exports/MonsterSlam-<version>-macos.zip
# (ADR 0015), Linux → exports/MonsterSlam-<version>-linux.x86_64 (ADR 0030); die Version steht
# nur in project.godot (config/version), build.sh gleicht export_presets.cfg daran an:
./build.sh            # alle; ./build.sh windows | macos | linux für eins
```

- Der Wrapper nimmt in einem Klon unter WSL den Linux-Build
  (`~/.local/share/godot-4.7/`), auf einem Windows-Laufwerk (`/mnt/c/…`) den
  **Konsolen**-Build der Windows-EXE; `GODOT=… tools/godot.sh` überschreibt das. Mit
  `GODOT_WINDOW=1` rendert er unter WSLg über Mesa `d3d12` auf der GPU, sonst würde die CPU
  rechnen (llvmpipe).
- Physik und `SceneTreeTimer` laufen headless nach Wanduhr — lange genug laufen lassen.
- GDScript-Änderungen end-to-end prüfen, bevor sie als funktionierend gemeldet werden.
- **Editor und EXE haben getrennte `user://`**: jeder Lauf mit dem Editor-Binary (auch
  `tools/godot.sh`, Tests, CI) nutzt `%APPDATA%\Monster Slam (Entwicklung)` (unter Linux
  `~/.local/share/Monster Slam (Entwicklung)`), die installierte EXE
  `%APPDATA%\Godot\app_userdata\Monster Slam`
  (`config/use_custom_user_dir.editor` in `project.godot`). Nie auf die Basis-Schlüssel
  ausweiten — sonst zieht die EXE mit und verliert die Profile der Spieler.
- **Ein echter Kampf headless spielt im aktiven Entwicklungsprofil** und schreibt Lernstand,
  Sitzungen und Spur. Deshalb in einem `zz-`-Profil fahren und dessen Dateien danach
  einzeln wegräumen.
- **Nie eine Datei aus einer Sicherung pauschal nach `user://` zurückspielen.** Oft läuft
  parallel ein Spiel, die Spur ist offen und wird angehängt — ein `cp` hat schon eine
  laufende Sitzung überschrieben (NUL-Bytes in der Spur). Nur eigene Zeilen oder Dateien
  gezielt entfernen, vorher prüfen, ob Godot läuft
  (`/mnt/c/Windows/System32/tasklist.exe | grep -i godot`; ohne Pfad findet die WSL-Shell
  es nicht, und `grep` verschluckt den Fehler).
- **Löschen nur einzeln benannt**, nie mit Wildcard (`rm dir/*.png`).

## Was in welches Repo gehört

Das Hauptrepo `pesse/monster-slam` ist **öffentlich**. Vokabel- und Satzdaten stammen aus
urheberrechtlich geschütztem Lehrbuchmaterial und liegen im privaten Submodule
`data/language/` (`pesse/monster-slam-content`).

- Sprachdaten (`lexemes`, `lexeme_forms`, `lexeme_relations`, `sentences`,
  `sentence_lexemes`) → im Submodule committen und pushen, danach den Pointer im Hauptrepo.
- Spielkonfiguration (`monsters`, `bosses`, `waves`, `skills`, `spells`,
  `task_definitions`, `monster_task_rules`) und Karten (`assets/maps/`) → Hauptrepo.
- `raw/` (Buchscans) gehört in **kein** Repo.
- **Vor jedem Commit im Hauptrepo:** keine Wortlisten, Lexem- oder Satzdaten in Code,
  Docs, Tests oder Reports. Einzelne Vokabeln sind urheberrechtlich frei — Beispiele,
  Konzeptbilder, Screenshots und Test-Prompts mit einzelnen Wörtern sind immer ok;
  geschützt ist die Sammlung (Listen, Unit-Zuordnungen, Sätze).
- Nur lokal, nie committen: `assets/maps/*/drafts/` (steht in `.git/info/exclude`).
- Jeder Content-Generierungslauf (Vokabeln, Formen, Relationen, Sätze) wird in einem
  nicht öffentlichen Generierungsprotokoll festgehalten (Ansatz, Modell, Ergebnis).
- Die Rohspur (`user://logs/*_trace.jsonl`) enthält getippte Kindertexte und Lemmata — sie
  verlässt den Rechner nicht. Hinaus geht nur, was `TraceSanitizer` daraus macht (ADR 0021);
  ein neues Spurereignis oder -feld wird dort bewusst eingetragen, sonst bleibt es daheim.
- Was der Statistik-Kanal aus `user://progress/` sendet, steht in
  `StatsUploader.SNAPSHOT_FILES` (Allowlist je Datei). Nie: Profilname, player_id,
  getippter Text. Die Auswertung (`stats-data/`, `tools/stats/report.py`) bleibt lokal.
- Der Spielstand-Kanal der Browser-Fassung (`RemoteSave`, ADR 0036) sendet die
  Profildateien einer Sicherung ganz, aber ohne player_id. Er gehört nur zum
  Spielstand-Code, nie zu einem Namen.

## Geheimnisse

- Release-Signierschlüssel: nur im GitHub-Secret `RELEASE_SIGNING_KEY` (`*.pem` ist
  gitignored). Der öffentliche Schlüssel steht absichtlich in `src/update/release_key.gd`.
- HMAC-Geheimnis des Melde-Endpunkts: nur in `ms-secret.php` über dem Docroot — nicht ins
  Repo, kein GitHub-Secret, keine Konstante. Geprägte Token werden nicht committet.
- App-Schlüssel des Statistik-Kanals: nur im GitHub-Secret `STATS_APP_KEY` und in der
  gitignorierten `stats_key.cfg`, die `tools/stats/write_key.sh` vor dem Export schreibt.
  Er steckt in der EXE und ist damit kein Geheimnis, aber auch nichts fürs Repo.

## Release-Notes

Die Beschreibung eines GitHub-Releases ist der Text im Update-Dialog. Der Dialog zeigt
**alle** Releases, die seit der installierten Fassung dazukamen (Manifest trägt die der
letzten 7 Tage, mindestens 3; `tools/release/release_history.sh`) — bei mehreren Releases
am Tag liest ein Kind schnell zehn davon hintereinander. Deshalb kompakt: je Neuerung ein
fetter Titel und ein, zwei Sätze aus Spielersicht, keine technischen Details, keine
Aufzählung von Kleinkram; unter ~600 Zeichen je Release.

Dieselben Texte kommen beim Export als `docs/news.json` ins Spiel (`tools/release/news.py`,
die letzten 5 Releases) und stehen dort unter „Neuigkeiten“. Der fette Titel muss allein auf
seiner Zeile stehen, er trennt die Neuerungen. Die Browser-Fassung zeigt nur Neuerungen mit
`<!-- web -->` (im Titel oder Text); was nur Englisch, Latein oder die EXE betrifft, bleibt
ohne Markierung.

## Kommentare

Ein Kommentar sagt, was der Code nicht sagen kann: ein nicht offensichtliches Warum, eine
Einheit, einen Vertrag, eine Engine-Falle.
- Kein Hergang („war früher“, „hat schon einmal“), keine Abwägung gegen nicht gewählte
  Alternativen, keine Spielgefühl-Prosa, keine Liste der Aufrufer — das gehört in die
  Commit-Message, ein ADR, das Handbuch oder einen Testnamen.
- Was hier oder in einem ADR steht, wird nicht wiederholt; ein Verweis („ADR 0004“) genügt.
- Klassenkopf höchstens ~5 Zeilen, Konstanten: Bedeutung und Einheit.
- Magische Zahlen im Funktionsrumpf werden benannt oder kommentiert.
- Keine Großbuchstaben zur Betonung.
- `##` ist Editor-Doku: Verträge an `class_name`, Funktionen, Signalen und Exporten bleiben `##`.

## Harte Regeln

**Packs** (`docs/PACK_FORMAT.md`, ADR 0001) — die EXE enthält keine Sprachdaten:
- Kategorien stehen an **vier Stellen** und müssen übereinstimmen: `_by_category` in
  `src/core/content_registry.gd`, `CATEGORIES` in `src/content/pack_installer.gd` und in
  `tools/packs/build_packs.py`, dazu die `roots`/`include`-Blöcke in
  `data/language/packs.yaml` (ADR 0003).
- Jede Datei unter `data/` braucht **genau eine** Zuordnung in `data/language/packs.yaml`
  (der Build bricht sonst ab).
- **Nie ein Glob, der unter `data/language/` greift** — das Submodule liegt in `data/`;
  ein `**/*.json` im `game`-Pack hat schon einmal die geschützten Lexeme eingesammelt.
- Ein Pack, der ein Feld ausliefert, das ältere Clients nicht kennen, hebt sein
  `min_app_version`.

**Laufzeit:**
- `user://` ist der einzige beschreibbare Ort; `res://` ist im Export read-only.
- Gespeichert wird nur der Ursprungswert, alles Abgeleitete wird gerechnet (`total_xp`
  statt Level, gelernte Knoten statt ausgegebener Punkte). Kein zweiter Zähler daneben.
- **Spielstand** (ADR 0024): Profildateien und `settings.cfg` schreibt nur `SaveStore`,
  wann, entscheidet `SaveCoordinator` (Wellengrenze, nie mitten in der Welle). Ein Speicher
  ruft `mark_dirty`, nie selbst `FileAccess.WRITE`. Unlesbar ist nie „neu“ und wird nie
  überschrieben. Eine neue Profildatei kommt in `PROFILE_SUFFIXES`, ein Wert, der nur
  wächst, in `SaveGuard.MONOTONIC`, und in `MS_SAVE_SUFFIXES` von
  `server/spielstand/spielstand.php` (ADR 0036). Statistik- und Spielstand-Kanal lesen nur
  Sicherungen.
- Schwierigkeit hat **ein** Maß: `t - c` in `WaveGenerator._build_plan`. Tempo, Punkte und
  Erfahrung sind Projektionen davon; kein eigenes Maß daneben bauen.
- `TraceLog` wird nur vom EventBus ausgelöst und wirkt nie zurück: es liest Zustand
  (`GameState`, `PlayerProgress`, das Profil aus `UserSettings`), schreibt nur die Spur und
  sendet kein Signal. Braucht die Spur ein neues Ereignis, bekommt der EventBus ein Signal.
  Felder der Spur und der Pack-Formate kommen dazu, sie werden **nicht umbenannt**.
- `Engine.time_scale` gehört `SlowMotion`; wer das Tempo ändern will, tut es dort.
- Token-Format des Melde-Kanals hat zwei Implementierungen (`tools/report/mint_token.py`,
  `server/melden/token.php`): jede Änderung an beiden, beide `--self-test` müssen passen.
- Marker in den von `tools/report/to_issues.py` angelegten Issues nicht löschen.

**Festung: eine Stufe je Unit** (Issue #21, `src/progression/fortress_tier.gd`):
- Die Stufe misst den Anteil gemeisterter **Wörter** einer Unit (beide Richtungen,
  `PlayerProgress.masterable` im Nenner), Schwellen 10/32/53/75 %, +25 HP je Stufe.
- Ein Verb mit `irregular: true` ist erst mit seinen Formaufgaben gemeistert (ADR 0009,
  `Learnables.form_requirements`), außer Bonus-Formen (ADR 0012) — in jeder Sprache;
  neue unregelmäßige Verben bekommen das Feld beim Erzeugen. Keine Zusatzbedingung für
  Stufe 4.
- Eine Unit nur mit Fachbegriffen hat die Stufe aus gemeisterten Begriffen
  (`FortressTier.term_group`, gezählt in `TermQuiz.counts`, ADR 0035), auf Karten und im
  Wehrgang. In `unit_tiers` kommen Begriffe nicht.
- Im Kampf gilt die schwächste Unit des Scopes; ein Teil-Scope oder Tag-Filter wertet die
  **ganze** Unit. Gezählt wird nur in `FortressTier.unit_tiers` — `StatsScreen.unit_rows`
  baut darauf auf, keine zweite Zählregel.
- Der HP-Bonus geht in dasselbe `max_health` wie `SkillBook.bonuses()`; ein Anstieg mitten im
  Lauf über `GameState.grow_fortress`. Das Debug-Panel baut nur das Bild um.

**Karte und Laufanfrage** (ADR 0006, `docs/ARCHITECTURE.md` „Karte und Laufanfrage"):
- Kampf und Boss lesen Scope, Tags und Aufgabenpool über `RunRequest`, **nie** direkt aus
  `UserSettings` — sonst spielt ein Level mit alten Expertenmodus-Filtern.
- Kein gespeicherter Level-Abschluss und keine Sperre: die Stufe eines Levels kommt aus
  `FortressTier.part_tiers`/`unit_tiers`. Gespeichert werden nur Boss-Siege (`BossRecord`).
- Karten kommen als offener Pack je Buch (`maps-<book>`, Begleiter des Sprach-Packs,
  ADR 0031), die EXE trägt keine; Quelle ist `assets/maps/<book>/` (`map.json` und die
  WebPs). Gezeichnet wird nur in `MapCanvas`, Punkte setzt `scenes/dev/map_lab.tscn`.
  Ein neues Buch mit Karte bekommt einen `maps-<book>`-Eintrag in `packs.yaml`. Bilder ohne
  Schrift und ohne Vokabeln, je Buch ein eigenes Thema. Die Buchkarte ist ein Luftbild
  eines Kontinents oder Archipels mit einer eigenen Biomzone je Unit; die Gebietskarte
  zeigt eine Zone aus der Nähe als Low-Poly-Brett wie die Kampfmodelle. Die Bilder
  entstehen außerhalb dieses Repos.
- Es gibt keinen Grundwortschatz mehr: jedes Lexem trägt `book` und `unit`.
- Jede Unit mit Gebietsbild nennt unter `themes` in `map.json` ein `BattleTheme`
  (`assets/battle_themes/`) — der Kampf steht in der Landschaft der Karte. Ein Stop mit
  anderer Umgebung (Siedlung, Stadtpark) bekommt ein eigenes über
  `{ "default": …, "<key>": … }`; das Licht teilt er über `light_from` mit der Unit. Farben am Bild
  der Werkbank abstimmen (`battle_theme_lab`), nicht an den Zahlen. Deko-Modelle eines
  Themas liegen unter `assets/models/`; eigene baut `src/dev/model_forge.gd` in der Größe
  ihres Platzes (Vergleich: `-- --specimens`). Bodentexturen sind grau und kacheln
  (8 × 8 m); was gemalt wird, steht in `assets/textures/ground/BRIEF.md` — eine neue
  Textur zuerst dort bestellen.

**Satzbewertung und Boss** (ADR 0004, `docs/ARCHITECTURE.md` „Sätze bewerten"):
- Ein Treffer in `accepted` schlägt jede Stolperstelle; ohne Schlüsseltreffer gibt die
  Prüfkarte **kein** Urteil, und die Nähe (`overlap`) ist nie eine Güte.
- Stufe 1 darf nur heben, nie senken. Lokal spricht sie nur mit `127.0.0.1`, in die Cloud
  geht sie nur mit eigenem Schlüssel und eigener Zustimmung (ADR 0025). Wo sie nicht hebt,
  erklärt lokal ein zweiter Aufruf ohne Schlüssel, in der Cloud derselbe Aufruf; ohne
  gefundenen Fehler gibt es keine Erklärung (ADR 0005). Die Begründung des Urteils wird nie gezeigt.
- Prompts (`StageOnePrompts`) und Regelkatalog (`GrammarRules`) werden in einer eigenen
  Messumgebung geändert und gemessen und erst dann wörtlich übernommen (ADR 0005).
- Ein Boss trägt keine Sätze, sondern eine `sentence_rule` — Sätze liegen im Submodule.
- Die Normalisierung gibt es einmal (`AnswerEvaluator.tokens()`), das Auswahlmaß ist `t - c`.
- Sätze gibt es je Unit (`sentences/en_<band>_unit<n>.json`), erzeugt nach einer nicht
  öffentlichen Generierungsvorgabe: deutscher Satz, `grammar_tags` und Musterlösung
  tragen dieselbe Form, und Tags nur aus `GrammarRules.RULES`.
- Neue Felder am Satz heben `min_app_version` **an den Access-Paketen** (derzeit 0.10.0),
  nicht global. Erst die App veröffentlichen, dann im Content-Repo nach `main`.
- Kein Test startet `llama-server` oder spricht mit einem Dienst.

**Oberfläche:**
- Statische UI als `.tscn` im Editor-Format, nicht im Code. Was zur Laufzeit in
  variabler Zahl entsteht, kommt aus einer `.tscn`-Vorlage für ein Element (`instantiate()`).
- Im Kampf-HUD keine Hinweise (kein `Hints.attach`): gespielt wird meist ohne Maus.
  Erklärungen gehören in den Bestätigungsdialog; XP steht nur als Ring da.
- Raum und Typografie nur aus `scenes/ui/ui_theme.tres` über `theme_type_variation` —
  kein `theme_override_…`, keine `add_theme_*_override`. Abstände nur 0/4/8/16/24. Kein
  MarginContainer in einem PanelContainer; in jeden ScrollContainer ein `Gutter`.
  (`tests/theme_discipline_test.gd`)
- Erklärungen nur über `Hints.attach` / `Hints.attach_live`, **nie `tooltip_text`**;
  am kleinsten Knoten anmelden, nie an einer Screen-Wurzel. (`tests/hint_discipline_test.gd`)
- Dialoge als Overlay (`ConfirmDialog`), kein Godot-`Window` — das skaliert nicht mit.
- Die Bezugsgröße (`content_scale_size`) setzt nur `UiScale.apply` (ADR 0017); wer mehr
  Platz braucht, hebt `UiScale.floor_size`.
- Randlayout gegen **1152×648** prüfen (siehe „Fallen"); die Kopfleiste ist voll
  (`tests/hud_header_test.gd`), Neues gehört woandershin.
- Ein Screen, der in der Bildmitte hängt, ändert seine Größe nicht, solange er sichtbar
  ist: sperren und umbeschriften statt ein-/ausblenden; Inhaltsentscheidungen vor dem
  Anzeigen.
- **Symbole im Text** (⚔ ❤ ✓ ▸) sind eigene Grafiken in `assets/fonts/symbols/` (ADR 0037).
  Ein neues Zeichen in `tools/fonts/build_symbols.py` eintragen und beide Schriften neu bauen;
  `symbol_font_test` meldet fehlende. Eine neue Schrift im Theme braucht dieselben `fallbacks`.
- Das Handbuch (`docs/handbuch/`) liegt auch in der EXE und öffnet über `Handbook.open`
  (ADR 0019). Ein „?“ (`HandbookLink`) zeigt auf eine Überschrift: umbenennen nur mit der
  Szene (`tests/handbook_test.gd`); ein neues Kapitel gehört in die Liste in `README.md`,
  betrifft es den Wehrgang, auch in die von `ISTQB.md`. Verweise auf Kapitel nur als Link
  „[Kapitel N](datei.md)“: die ISTQB-Fassung zählt neu (ADR 0019, Nachtrag). Nach einer neuen
  Reihenfolge `python3 tools/handbook/renumber.py`.
- Entwickler-Werkbänke liegen unter `scenes/dev/`, `src/dev/` (im Export ausgeschlossen),
  nie als Knopf im Startmenü. Jede Taste einer Werkbank hat auch einen Knopf.

## Tests

- `user://` ist für alle Editor-Läufe dasselbe Verzeichnis und enthält das Entwicklungsprofil.
  Tests auf Wallet, PlayerLevel, SkillBook, TraceLog laufen auf eigenen Instanzen mit
  `zz-`-Profil und räumen ihre Dateien weg. Fixture-Packs bekommen eine `zz-`-Id (Packs
  werden nach Id sortiert, der letzte gewinnt).
- Nach einem Test, der Packs installiert, `user://content` aufräumen — ein
  liegengebliebener Pack überschreibt im Entwicklungslauf das Submodule.
- Kein Test fährt eine ganze Welle.
- Unter gdUnit4 speichert das Autoload `SaveCoordinator` nicht (`_under_test`). Wer
  Speichern prüft, baut eine eigene Instanz mit eigenen Ordnern (`save_coordinator_test`).
- Neue Fixtures nach `tests/fixtures/` (dort ist jede Zeilenenden-Umwandlung aus).
- Größen je Achse prüfen: `assert_vector(...).is_less_equal(...)` vergleicht lexikografisch.

## Fallen

- **Umbenennen ist unter Windows „Ziel löschen, dann verschieben“**, und fsync gibt es
  nicht. Dazwischen kann ein Ziel fehlen und nur die `.tmp` stehen — `SaveCoordinator`
  räumt das beim Öffnen auf (Journal). Nie eine `.tmp` von Hand löschen, solange das
  Spiel läuft.
- **Godot schreibt offene Dateien um.** Jeder Lauf, auch headless, lädt und speichert die
  im Skripteditor offenen Dateien und stellt ihre Einrückung auf Tabs um — auch Markdown,
  JSON und Dateien im Submodule. `tools/godot.sh` setzt reine Einrückungsänderungen danach
  zurück und meldet alles andere. Ein offener GUI-Editor schreibt auch Sekunden später
  noch nach — vor jedem Commit `git diff -w --stat` gegen `git diff --stat` halten und
  reine Einrückungsänderungen zurücksetzen. Markdown und JSON deshalb nicht im
  Skripteditor offen lassen.
- **Der Editor bringt jede `.tscn`/`.tres` beim Öffnen in sein Format** (uid, `unique_id`,
  Reihenfolge, ohne Standardwerte). Eine von Hand oder per Skript geschriebene Datei
  taucht danach als geändert auf. Vor dem Commit normalisieren:
  `tools/godot.sh --editor -s res://src/dev/resave_resources.gd -- <dateien>`
  (bei geschlossenem Editor; wiederholen, bis nichts mehr geändert wird).
- **Das Vollbild ist der schmalste Fall.** `canvas_items`/`expand` dehnt die längere Achse;
  ein maximiertes Fenster ist breiter als 1152, das Vollbild auf 16:9 bei großer Menügröße
  nicht. Was im Fenster passt, kann im Vollbild abgeschnitten sein.
- **Ein umbrechendes Label meldet als Mindestgröße 1 px Breite und die Höhe dafür.** Wo
  keine echte Breite ankommt (unsichtbare Seite im `PageStack`, von Hand gesetzte
  Kartengröße), braucht es `custom_minimum_size.x` oder die Breite vor dem Messen.
- **Geladene Ressourcen sind geteilt.** Ein Mesh oder Material aus dem Cache zu ändern
  trifft jede andere Instanz; erst kopieren.
- **Der Renderer ist `gl_compatibility`**: `GeometryInstance3D.transparency` gibt es dort nicht.
- **Der erste Auftritt eines Effekts übersetzt Shader** und hält das Bild an (kalt bis 1,5 s).
  Kampf und Boss zeigen deshalb hinter dem geschlossenen Schleier alles einmal (`FxWarmup`);
  ein neuer Effekt, ein neues Material oder eine neue Schriftgröße im Kampf gehört dort
  hinein. Im Browser dauert ein Shader kalt bis 1 s und kein Bild erscheint so lange: was
  mehrere neue Sorten zeigt, geht über `ShaderSteps`, sonst steht der Ladebalken. Was erst später vorkommen kann (Ich-Sicht nach dem Umschalten, Mini-Boss,
  nachgekaufte Zauber), holt der Wellenkampf verdeckt unter dem Boden nach
  (`FxWarmup.run_hidden`). Messen: `battle_theme_lab -- --hitches [--warm]` mit leerem `user://shader_cache`.
- **Kopflos gibt es keine Mausereignisse** — `gui_get_hovered_control()` ist im Test leer;
  dafür gibt es `Hints.probe`.
- **Ein Autoload läuft nach `_initialize()` eines `-s`-Skripts** — eine dort gesetzte
  Test-Id (z. B. `Wallet.player_id`) ist danach wieder überschrieben.
- **`HTTPRequest` mit `use_threads` liest blockierend**, und `cancel_request()` — auch der
  eigene `timeout` — wartet auf den Thread. Eine stumme Verbindung friert dann das ganze
  Spiel ein. Was während des Spiels oder mit `timeout` sendet, läuft ohne Thread.
