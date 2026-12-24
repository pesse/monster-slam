class_name FightForm
extends Node
## Der Vertrag einer Kampfform im Gerüst `Fight` (ADR 0040, Punkt 2), ohne Logik. Das Gerüst ruft nur diese Methoden, die Form meldet mit den Signalen nach oben.
## Eine Form überschreibt jede Methode, die hier einen Fehler meldet; Formen erben nicht
## voneinander. Ihre Bühne und Eingabe sind Kinder der Form.
##
## Ergebnis einer Welle (`wave_finished`, `fortress_fell`, `open_wave`), nur Tatsachen:
##   correct, missed: int   richtig, falsch (bzw. durchgelassen)
##   score, xp: int         Punkte und verbuchte Erfahrung der Welle
##   damaged: bool          ob die Festung in der Welle Schaden nahm
##   played: Array          die gespielten Aufgaben als Karten für `LeakReveal.play`
##   remaining, total: int  nur `open_wave`: Monster, die noch kommen oder stehen, und alle
##                          der Welle; 0 übrig heißt, sie läuft schon aus (Esc rastet dann nicht)
## Weitere Schlüssel in `open_wave` gehören der Form: das Gerüst legt sie beim Rasten
## unverändert ab und gibt sie in `start_wave` zurück.
## Der Lauf endet, wenn die Festung fällt oder der Spieler rastet oder geht (ADR 0040, Punkt 8).

## Die Welle ist geschafft, die Festung steht.
signal wave_finished(result: Dictionary)
## Die Festung ist gefallen; `result` ist das der angefangenen Welle.
signal fortress_fell(result: Dictionary)
## `GameState` hat sich ohne EventBus-Signal geändert; das Gerüst zeichnet die Kopfleiste neu.
signal state_changed

## Plätze des Gerüsts (Punkt 3), die eine Form mit `slot_content` füllt: Extras der
## Kopfleiste, die Leiste über der Eingabe (neben dem Pausenknopf) und die Wahl vor der
## nächsten Welle im Abschluss (`WaveStats.set_choice`).
const SLOT_HEADER := &"header"
const SLOT_INPUT_BAR := &"input_bar"
const SLOT_NEXT_WAVE := &"next_wave"
const SLOTS: Array[StringName] = [SLOT_HEADER, SLOT_INPUT_BAR, SLOT_NEXT_WAVE]


## Darüber bucht die Form jede Antwort; das Gerüst setzt es, bevor es sie einhängt.
var ledger: AnswerLedger


## Die Beschreibung der Form (`FightKinds`), wie sie die Lauf- und Wellensignale tragen.
func describe() -> Dictionary:
	_missing("describe")
	return {}


## Die Festungsstufe des Laufs (0..FortressTier.MAX_TIER); vor `start_run` gefragt.
func fortress_tier() -> int:
	_missing("fortress_tier")
	return 0


## Zeigt die Festung in Stufe `tier`: beim Start, wo `grown_hp` 0 ist, und an der
## Wellengrenze, wenn sie um `grown_hp` HP gewachsen ist; dann zeigt die Form den Ausbau.
## Die HP bucht das Gerüst. Awaitbar.
func show_fortress(_tier: int, _grown_hp: int) -> void:
	_missing("show_fortress")


## Stellt den Lauf auf, nach `GameState.apply_skills` mit denselben `bonuses`. `carry` ist,
## was `run_carry` beim Rasten ablegte, leer bei einem neuen Lauf. false: es gibt nichts zu
## spielen, dann kommt keine Welle.
func start_run(_bonuses: Dictionary, _carry: Dictionary) -> bool:
	_missing("start_run")
	return false


## Was die Form über die Wellen hinweg trägt und beim Rasten ablegt, nur Felder, die der
## Stand schon kennt (RunSave.build: `difficulty`, in `run_ended` als `difficulty_last`);
## leer, wenn sie nichts trägt.
func run_carry() -> Dictionary:
	return {}


## Zeigt hinter dem geschlossenen Schleier alles einmal, was im Lauf erscheinen kann
## (`FxWarmup`); awaitbar.
func warm_up() -> void:
	_missing("warm_up")


## Die Bühne im Zoom zwischen Karte und Kampf; `factor` von `SceneZoom.FROM` bis 1.
func zoom(_factor: float) -> void:
	_missing("zoom")


## Dauer (s) einer eigenen Bewegung beim Kampfstart, die `zoom` statt des Einzoomens zeigt
## (FightFrame.intro_time); 0: keine.
func intro_time() -> float:
	return 0.0


## Vor `begin`: die Bewegung aus `intro_time` kommt; bis sie endet, erscheinen keine Monster.
func expect_intro() -> void:
	pass


## Beginnt die Welle `number` (ab 1). `carry`: was eine gerastete Welle schon hinter sich hat,
## wie `open_wave` es gab (Punkt 7); dann kommen nur ihre übrigen Monster, als neue. Sonst
## leer. Setzt Wellennummer, -id und -größe in `GameState`.
func start_wave(_number: int, _carry: Dictionary) -> void:
	_missing("start_wave")


## Sperrt die Eingabe (Pause, Rückfrage, Abschluss) oder gibt sie frei.
func set_input_enabled(_on: bool) -> void:
	_missing("set_input_enabled")


## Was die angefangene Welle schon hinter sich hat, als Ergebnis mit `remaining` und
## `total`; Grundlage zum Rasten. Ein Monster auf dem Feld zählt nicht als erledigt.
func open_wave() -> Dictionary:
	_missing("open_wave")
	return {}


## Die angefangene Welle endet ohne Ergebnis, weil der Spieler rastet oder geht: es kommt
## nichts mehr, und was noch läuft, bucht nichts mehr.
func stop_wave() -> void:
	pass


## Tippt der Spieler gerade? Dann ist ein bares P ein Buchstabe, keine Pause.
func is_typing() -> bool:
	return false


## Läuft in der Form etwas, das weder Pause noch Einstellungen unterbrechen dürfen, etwa ein
## Standbild, das den Baum selbst anhält und wieder freigibt? Nach der Feier fragt das Gerüst
## selbst.
func is_busy() -> bool:
	return false


## Wie das Gerüst die Teile zeigt, die es für die Form führt:
##   reveal_title, reveal_reportable, reveal_max_hold_time  für `LeakReveal`
##   missed_name  die Zeile für `missed` im Abschluss
##   stats        weitere Felder für `WaveStats.show_stats` (`difficulty`, `mastery_done`,
##                `shop`)
## Fehlt ein Schlüssel, gilt der Standard des Teils. Gefragt wird nach jeder Welle neu.
func presentation() -> Dictionary:
	_missing("presentation")
	return {}


## Der Inhalt der Form für den Platz `slot` (SLOTS); null lässt ihn leer.
func slot_content(_slot: StringName) -> Control:
	return null


## Die Stelle in der Bühne der Form, an der die Leiste über der Eingabe steht; das Gerüst
## gibt ihr die Größe der Leiste. null: die Leiste steht unten rechts.
func bar_place() -> Control:
	return null


func _missing(method: String) -> void:
	push_error("%s: FightForm.%s fehlt" % [get_script().resource_path, method])
