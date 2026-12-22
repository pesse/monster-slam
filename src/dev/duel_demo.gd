extends Node
## Treiber der Duell-Werkbank (battle_theme_lab -- --duel): DuelStage mit erfundenen Fragen,
## ohne Lernstand, Buchung und Spur. Ein Treffer nimmt der Festung HIT_DAMAGE.

## Leben der Festung und was ein Treffer davon nimmt.
const FORTRESS_HP := 100.0
const HIT_DAMAGE := 25.0
## Erfundene Fragen; einzelne Wörter.
const DEFEND := [
	{"prompt": "go → Simple Past", "type": "verb", "options": ["went", "goed", "gone", "wented"], "answer": 0},
	{"prompt": "see → Past Participle", "type": "verb", "options": ["saw", "seen", "seed", "sawn"], "answer": 1},
	{"prompt": "write → Simple Past", "type": "verb", "options": ["writed", "written", "wrote", "writ"], "answer": 2},
]
const ATTACK := [
	{"prompt": "Haus", "type": "noun", "accepted": ["house"]},
	{"prompt": "Baum", "type": "noun", "accepted": ["tree"]},
	{"prompt": "Burg", "type": "noun", "accepted": ["castle"]},
]

## Wie DuelStage.
var ground: Callable
var goal_z := 0.0
var autoplay: Array = []
var on_moment: Callable

var _stage: DuelStage
var _fortress := FORTRESS_HP
var _asked := {DuelStage.PICK: 0, DuelStage.TYPE: 0}


func _ready() -> void:
	_stage = DuelStage.new()
	_stage.bench = true
	_stage.ground = ground
	_stage.goal_z = goal_z
	_stage.autoplay = autoplay
	_stage.on_moment = on_moment
	add_child(_stage)
	_stage.answered.connect(_on_answered)
	_stage.restart_requested.connect(start)


## Von vorn.
func start() -> void:
	_stage.stop()
	_fortress = FORTRESS_HP
	_stage.set_fortress(1.0)
	_asked = {DuelStage.PICK: 0, DuelStage.TYPE: 0}
	_stage.run(_next, func(q: Dictionary, typed: String) -> bool:
		return Array(q["accepted"]).has(typed.strip_edges().to_lower()))


func _next(phase: String) -> Dictionary:
	var list: Array = DEFEND if phase == DuelStage.PICK else ATTACK
	var q: Dictionary = list[_asked[phase] % list.size()]
	_asked[phase] += 1
	return q


func _on_answered(_q: Dictionary, phase: String, correct: bool, _chosen: int, _typed: String,
		_ms: int) -> void:
	# Nur eine verpatzte Abwehr trifft; ein falscher Angriff kostet nichts.
	if correct or phase != DuelStage.PICK:
		return
	_fortress = maxf(_fortress - HIT_DAMAGE, 0.0)
	_stage.set_fortress(_fortress / FORTRESS_HP)
	if _fortress <= 0.0:
		get_tree().create_timer(1.0).timeout.connect(start)
