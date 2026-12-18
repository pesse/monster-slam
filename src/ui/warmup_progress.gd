class_name WarmupProgress
extends VBoxContainer
## Fortschritt des Vorwärmens hinter dem geschlossenen Schleier (FxWarmup): ein Balken und ein
## Spruch, der alle LINE_TIME Sekunden wechselt. Erscheint erst nach SHOW_DELAY, damit ein
## schneller Rechner nur den Schleier sieht. Gerechnet nach der Wanduhr: das Vorwärmen hält
## einzelne Bilder lange an.

## Sekunden, bis Balken und Spruch erscheinen.
const SHOW_DELAY := 0.4
## Sekunden je Spruch.
const LINE_TIME := 3.0

const LINES: PackedStringArray = [
	"Die Monster putzen sich noch die Zähne …",
	"Pfeile werden gespitzt …",
	"Der Bogen wird neu bespannt …",
	"Ein Skelett sucht seinen linken Fuß …",
	"Die Festung macht noch Liegestütze …",
	"Die Wörter stellen sich in einer Reihe auf …",
	"Die Zauber werden aufgeladen …",
	"Ein Monster hat den Weg vergessen und fragt nach …",
	"Das Gras wird gekämmt …",
	"Der Wind übt noch das Pusten …",
	"Die Burgmauer wird frisch verputzt …",
	"Die Monster üben ihr gruseligstes Gesicht …",
	"Die Vokabeln wärmen sich auf …",
	"Ein Goblin bindet sich die Schuhe …",
	"Die Kanonenkugeln werden poliert …",
	"Der Blitz sucht noch seine Wolke …",
	"Die Monster zählen bis drei …",
	"Die Sonne wird zurechtgerückt …",
	"Ein Zauberer hat seinen Hut verlegt …",
	"Die Festung holt tief Luft …",
]

@onready var _line: Label = %Line
@onready var _bar: ProgressBar = %Bar

var _started_usec := -1
var _line_usec := 0
var _last := -1


func _ready() -> void:
	modulate.a = 0.0
	set_process(false)


## Ab jetzt läuft das Vorwärmen; der Balken steht auf 0.
func start() -> void:
	_bar.value = 0.0
	_started_usec = Time.get_ticks_usec()
	_line_usec = 0
	modulate.a = 0.0
	set_process(true)


## Stand des Vorwärmens, `k` von 0 bis 1.
func set_progress(k: float) -> void:
	_bar.value = clampf(k, 0.0, 1.0)


## Fertig: der Balken ist voll und bleibt stehen, bis der Schleier geht.
func finish() -> void:
	_bar.value = 1.0
	set_process(false)


func _process(_delta: float) -> void:
	var now := Time.get_ticks_usec()
	if now - _started_usec < int(SHOW_DELAY * 1_000_000.0):
		return
	modulate.a = 1.0
	if _line_usec == 0 or now - _line_usec >= int(LINE_TIME * 1_000_000.0):
		_line_usec = now
		_last = next_line(_last, LINES.size(), randi())
		_line.text = LINES[_last]


## Die Stelle des nächsten Spruchs: zufällig aus `count`, nie zweimal derselbe hintereinander.
## `roll` ist eine Zufallszahl.
static func next_line(last: int, count: int, roll: int) -> int:
	if count <= 1:
		return 0
	if last < 0:
		return absi(roll) % count
	return (last + 1 + absi(roll) % (count - 1)) % count
