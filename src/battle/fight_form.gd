class_name FightForm
extends Node
## Der Vertrag einer Kampfform im Gerüst `Fight` (ADR 0040, Punkt 2), ohne Zustand und ohne
## Logik. Das Gerüst ruft nur diese Methoden, die Form meldet mit den Signalen nach oben.
## Eine Form überschreibt jede Methode, die hier einen Fehler meldet; Formen erben nicht
## voneinander. Ihre Bühne und Eingabe sind Kinder der Form.
##
## Ergebnis einer Welle (`wave_finished`, `fortress_fell`, `open_wave`), nur Tatsachen:
##   correct, missed: int   richtig, falsch (bzw. durchgelassen)
##   score, xp: int         Punkte und verbuchte Erfahrung der Welle
##   damaged: bool          ob die Festung in der Welle Schaden nahm
##   played: Array          die gespielten Aufgaben als Karten für `LeakReveal.play`
##   last: bool             nur `wave_finished`: danach kommt keine Welle mehr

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


## Die Beschreibung der Form (`FightKinds`), wie sie die Lauf- und Wellensignale tragen.
func describe() -> Dictionary:
	_missing("describe")
	return {}


## Die Festungsstufe des Laufs (0..FortressTier.MAX_TIER); vor `start_run` gefragt.
func fortress_tier() -> int:
	_missing("fortress_tier")
	return 0


## Stellt den Lauf auf, nach `GameState.apply_skills` mit denselben `bonuses`. false: es
## gibt nichts zu spielen, dann kommt keine Welle.
func start_run(_bonuses: Dictionary) -> bool:
	_missing("start_run")
	return false


## Zeigt hinter dem geschlossenen Schleier alles einmal, was im Lauf erscheinen kann
## (`FxWarmup`); awaitbar.
func warm_up() -> void:
	_missing("warm_up")


## Die Bühne im Zoom zwischen Karte und Kampf; `factor` von `SceneZoom.FROM` bis 1.
func zoom(_factor: float) -> void:
	_missing("zoom")


## Beginnt die Welle `number` (ab 1). `carry`: was eine gerastete Welle schon hinter sich hat
## (Punkt 7), sonst leer. Setzt Wellennummer, -id und -größe in `GameState`.
func start_wave(_number: int, _carry: Dictionary) -> void:
	_missing("start_wave")


## Sperrt die Eingabe (Pause, Rückfrage, Abschluss) oder gibt sie frei.
func set_input_enabled(_on: bool) -> void:
	_missing("set_input_enabled")


## Was die angefangene Welle schon hinter sich hat, als Ergebnis; Grundlage zum Rasten.
func open_wave() -> Dictionary:
	_missing("open_wave")
	return {}


## Wie das Gerüst die Teile zeigt, die es für die Form führt:
##   reveal_title, reveal_reportable, reveal_max_hold_time  für `LeakReveal`
##   missed_name  die Zeile für `missed` im Abschluss
## Fehlt ein Schlüssel, gilt der Standard des Teils.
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
