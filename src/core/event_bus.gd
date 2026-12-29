extends Node
## Global signal hub (autoload): systems talk through these signals instead of
## referencing each other directly.

## --- Wave / spawn lifecycle ---
## Eine Welle beginnt, in jeder Kampfform (ADR 0040); GameState setzt dabei die Rüstung instand.
signal wave_started(wave_id: String)
signal wave_totals(total: int)
## Eine Welle ist gewonnen, in jeder Kampfform; eine verlorene meldet sich nicht. `result` sind
## Tatsachen: `kind` und `answer_mode` der Form (FightKinds), `fortress_health` danach,
## `damaged` (nahm die Festung in dieser Welle Schaden), `correct`, `missed`.
signal wave_cleared(wave_id: String, result: Dictionary)
## Der Rest der Welle läuft im Zeitraffer durch. `unspawned` = noch nicht erschienen,
## `on_field` = gerade unterwegs.
signal wave_fast_resolved(unspawned: int, on_field: int)
## `task` ist die aufgelöste Aufgabe (TaskResolver), `monster` nur die Darstellung.
signal monster_spawned(monster: Dictionary, task: Dictionary)
## `task` wie oben, `damage` der angerichtete Schaden.
signal monster_reached_fortress(monster: Dictionary, task: Dictionary, damage: int)

## --- Player input & combat ---
signal answer_submitted(text: String)
## Jede abgeschickte Antwort, auch ohne passende Aufgabe. `verdict` = {matched, complete,
## exact, learnable_id, source_id, response_time_ms, canonical, candidates}, bei einer
## Falscheingabe dazu `unseen` (Ich-Sicht: auf dem Feld, nicht im Bild).
signal answer_judged(text: String, verdict: Dictionary)
## Der Lückentext des Mini-Bosses ist abgegeben (ADR 0041). `gaps` je Lücke {id: learnable_id,
## hit, exact}, `typed` das Getippte in derselben Reihenfolge, `duration_ms` die stehende Zeit.
signal cloze_submitted(cloze_id: String, gaps: Array, typed: Array, duration_ms: int)
## Eine Antwort im Duell (ADR 0042): `phase` "pick" (Karte) oder "type" (getippt), `chosen`
## die Karte 0–3 oder -1, `typed` das Getippte, `duration_ms` die Antwortzeit.
signal duel_answered(learnable_id: String, phase: String, correct: bool, chosen: int,
		typed: String, duration_ms: int)
## Der Champion des Duells ist gefallen, nach `rounds` gestellten Fragen.
signal duel_ended(rounds: int)
## Ein Mini-Boss ist besiegt (ADR 0043, Punkt 3); `kind` aus MiniBoss.KINDS, `flawless`:
## ohne durchgelassenen Splitter, ohne falsche Lücke, ohne eingesteckten Hieb.
signal mini_boss_won(kind: String, flawless: bool)
## Jede Zeichenänderung in der Antwort-Eingabe.
signal typing_activity()
## Eingabe abgeschickt oder geschlossen; die Zeitlupe endet sofort.
signal typing_stopped()
## Eingabe mit Enter geöffnet; die Zeitlupe hält bis `typing_stopped`.
signal typing_started()
## Stärke der Zeitlupe: 0.0 = Normaltempo, 1.0 = voll verlangsamt.
signal slow_motion_changed(intensity: float)
signal monster_defeated(monster: Dictionary, was_correct: bool)
signal fortress_damaged(amount: int)
## Der Hauptthread hat gestockt (`StallMeter`): `ms` Echtzeit bis zu diesem Frame. Kommt im
## ersten Physiktakt danach, vor den Spielknoten.
signal frame_stalled(ms: int)
## Die Grafikstufe des aktiven Profils ist umgestellt; stehende Kulissen ziehen nach.
signal graphics_quality_changed()

## --- Boss fights ---
signal boss_started(boss_id: String)
## `result` = { quality, stage, sure, hit }.
signal boss_answer_judged(sentence_id: String, text: String, result: Dictionary)
## Erklärung des Modells zur Antwort (ADR 0005).
signal boss_answer_explained(sentence_id: String, explanation: String)
signal boss_ended(boss_id: String, won: bool)
## Boss am Ende einer Unit besiegt (ADR 0006); kommt zusätzlich zu `boss_ended`.
signal boss_won(boss_id: String, unit_key: String)

## --- Schreib-Boss (ADR 0023) ---
## Eine Abgabe beim Schreib-Boss ist bewertet. `entry` hat die Felder von
## `WritingLog.FIELDS` (Boss, Abgabe-Nummer, Modell, Token, Dauer, erfüllte Kriterien,
## Wortzahl) — kein Text, kein Schlüssel.
signal writing_submitted(entry: Dictionary)

## --- Zauber (Verbrauchsgegenstände, ADR 0014) ---
## Ein Zauber hat gewirkt und ist verbraucht. Ein Zauber ohne Wirkung meldet sich nicht.
signal spell_activated(spell_id: String)

## --- Lauf (Sitzung) ---
## Ein Lauf umfasst alle Wellen bis zur gefallenen Festung oder zum Rückweg ins Menü, in
## jeder Kampfform. `form` ist ihre Beschreibung aus FightKinds (`kind`, `answer_mode`).
signal run_started(form: Dictionary)
## `summary` = { kind, answer_mode, wave_reached, last_wave_won }, im Wellenkampf dazu
## `difficulty_last`. Kommt auch nach einem Abbruch.
signal run_ended(summary: Dictionary)
## Der Lauf wird gerastet (ADR 0020). `next_wave` ist die Welle zum Weitermachen,
## `remaining` ihre übrigen Monster (0 an der Wellengrenze). Kommt direkt vor `run_ended`.
signal run_suspended(next_wave: int, remaining: int)
## Fortsetzung eines begonnenen Laufs, direkt nach `run_started`. `run_started_at` ist der
## Beginn des ursprünglichen Laufs, `added` die auf der Karte hinzugefügten Orte.
signal run_resumed(next_wave: int, run_started_at: int, added: Array)
## Eine Welle oder ein Bosskampf ist vorbei (BattleClock). `kind` ist "wave", "rampart"
## (Welle im Wehrgang) oder die Id des Bosses, `started_at` (unix) sein Beginn, `ms` die Zeit, in der er wirklich lief. Eine
## Welle meldet sich vor `run_ended`.
signal battle_timed(kind: String, started_at: int, ms: int)

## --- Wehrgang (ADR 0035) ---
## Lauf und Wellen melden sich über die gemeinsamen Signale (ADR 0040), die Antwort hier.
## Der erste Versuch an einem Monster; spätere Versuche melden sich nicht. `question` ist die
## gestellte Frage (TermQuiz.question), `chosen` der Index der gewählten Karte.
signal rampart_answered(learnable_id: String, correct: bool, question: Dictionary, chosen: int)

## --- Learning / spaced repetition ---
## `response_time_ms` ist 0 ohne gemessene Zeit (durchgelassenes Monster).
signal item_reviewed(item_id: String, correct: bool, response_time_ms: int)
## Eine Aufgabe ist zum ersten Mal gemeistert; nie ein zweites Mal für dieselbe Aufgabe.
signal task_mastered(task_id: String)
## Eine schon einmal gemeisterte Aufgabe sitzt nach einem Rückfall wieder.
signal task_regained(task_id: String)
## Ein Wort sitzt jetzt in allen Richtungen (Lexeme.mastery_directions), nach einem Rückfall
## auch wiederholt. Kommt direkt nach dem `task_mastered` oder `task_regained`, das es
## abgeschlossen hat.
signal lexeme_mastered(lexeme_id: String)
## Ein Fachbegriff sitzt jetzt in allen Aufgaben (TermQuiz.counts); wann und wie oft wie
## `lexeme_mastered`.
signal term_mastered(term_id: String)
## Plakette verdient: `id` wie in Badges, `tier` 1..4 oder 0 ohne Stufe.
signal badge_earned(id: String, tier: int)
## Erfolg freigeschaltet (Issue #74), `id` wie in Achievements; auch nachgetragene.
signal achievement_unlocked(id: String)
## Ein verstecktes Spielzeug der Gebietskarte (MapAmbience.poke): "fish" für einen
## gefangenen Fisch, sonst die Art der angefachten Quelle ("torch", "volcano", …).
signal secret_found(id: String)
## Das Wachkatapult hat ein gemeistertes Monster abgeschossen: erledigt, aber nicht
## beantwortet (kein Lernstand, keine Erfahrung, keine Punkte).
signal monster_catapulted(task: Dictionary)
## Der Donnerschlag (ADR 0014) hat ein Monster vom Feld genommen; erledigt wie beim Katapult.
signal monster_struck(task: Dictionary)

## --- Spielstand (ADR 0024) ---
## SaveGuard hat ein Speichern verweigert; `file` bleibt unverändert.
signal save_refused(file: String, reason: String)
## Mehr Skillpunkte ausgegeben als verdient, also verlorene Erfahrung; wird nur gemeldet.
signal skill_points_implausible(profile: String, available: int)
## Beschädigter Spielstand aus der Sicherung von `backup_at` (unix) zurückgeholt.
## `files` nennt die beschädigten Dateien (nur Endungen).
signal save_restored(files: Array, backup_at: int)
## Beschädigt und keine Sicherung: das Profil speichert nicht, bis der Spieler entscheidet.
signal save_damaged(files: Array)
