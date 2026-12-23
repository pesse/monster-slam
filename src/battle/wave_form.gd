class_name WaveForm
extends FightForm
## Der Wellenkampf als Form im Gerüst `Fight` (ADR 0040): spawnt Monster in 3D, gleicht
## getippte Antworten gegen sie ab und erkennt das Wellenende. Die Szene hat einen Node3D als
## Wurzel; `_world` ist sie mit diesem Typ.

## Die Kamerafahrt beim Kampfstart ist zu Ende (`zoom`).
signal intro_done

const MONSTER_SCENE := preload("res://scenes/entities/monster.tscn")
const FIRST_PERSON_SCENE := preload("res://scenes/battle/first_person_view.tscn")
const GOAL_Z := BattleScenery.GOAL_Z
const SPAWN_Z := BattleScenery.SPAWN_Z
const LANE_HALF_WIDTH := 8.0
const TYPING_POLL := 0.1       # s, so oft prüft der Spawn, ob die lange Antwort erledigt ist
const VIEW_CENTER_Z := BattleScenery.VIEW_CENTER_Z

const SHAKE_DURATION := 0.35
const SHAKE_MAGNITUDE := BattleScenery.SHAKE_MAGNITUDE
## Heranfahrt im Standbild (SpellingFreeze): Bildwinkel bzw. Bildgröße als Faktor und
## Anteil der Drehung bzw. des Wegs zum Ziel.
const SPELLING_FOV := 0.6
const SPELLING_TURN := 0.6
## Dauer der Kamerafahrt beim Kampfstart (s).
const FLIGHT_TIME := 6.0
## So viele Bilder steht ihr Anfang hinter dem Schleier.
const FLIGHT_WARM_FRAMES := 2
## Schlüssel in `_warmed` außer den Zauberwirkungen.
const WARMED_AURA := "boss_aura"
const WARMED_FIRST_PERSON := "first_person"
const WARMED_DUEL := "duel"
const SPELLING_ISO_SIZE := 0.6
const SPELLING_ISO_PAN := 0.6
const FLASH_CORRECT := Color(0.3, 1.0, 0.45)
const FLASH_WRONG := Color(1.0, 0.3, 0.3)

var _evaluator := AnswerEvaluator.new()
var _generator := WaveGenerator.new()
var _active: Array[Monster] = []
var _total: int = 0
var _spawned: int = 0
var _finished: bool = false
## Kein Spawn möglich: keine Welle, der Hinweis steht, Escape führt zurück.
var _no_content: bool = false

var _difficulty: int = 3           # 1..5, vom Spieler gewählt
var _wave_number: int = 1          # laufende Nummer (Anzeige + Skalierung)
var _wave_correct: int = 0         # richtig besiegte Monster dieser Welle
var _wave_leaked: int = 0          # an der Festung durchgelassene Monster dieser Welle
var _wave_leaked_tasks: Array[Dictionary] = []  # deren Aufgaben (prompt + accepted_answers), für die Auflösung
var _wave_played_tasks: Array[Dictionary] = []  # alle gespielten Aufgaben der Welle, richtig und falsch
var _score_at_start: int = 0       # Punktestand zu Wellenbeginn (für "+X" im Screen)
var _wave_xp: int = 0              # in dieser Welle verdiente Erfahrung (für den Screen)
# Bricht Spawn-Coroutinen einer alten Welle ab; _finished allein setzt die neue zurück.
var _wave_gen: int = 0
## Läuft der Rest der Welle gerade im Zeitraffer (siehe _fast_resolve_wave)?
var _fast_resolving: bool = false
## Während einer Feier abgeschickte Antworten, danach der Reihe nach ausgewertet.
var _held_answers: Array[String] = []
## Monster, nach deren Zerplatzen das Standbild der Schreibweise kommt: Instanz-Id ->
## [richtige Form, markierte Stellen]. Mit Pfeil oder Sturmangriff platzt es erst später.
var _spelling_due: Dictionary = {}
## Gezeigte Grundwörter der Welle: Lexem-id → Spawn-Nummer (WaveGenerator.pick()).
var _wave_shown: Dictionary = {}
## Neue Aufgaben mit Lösung auf dem Schild und ihre Wiederholung (ADR 0027), je Lauf.
var _intro := Introductions.new()
## Monster mit nicht gemeisterter Aufgabe seit `_open_from` (Spawn-Nummer: Wellenbeginn
## oder Fortsetzung); WaveGenerator.open_due() sagt, ob pick() Offenes vorziehen muss.
var _wave_open: int = 0
var _open_from: int = 0
## Monster mit einer Endung seit `_open_from` (WaveGenerator.endings_allowed()).
var _wave_endings: int = 0
## Testliste (TestPlaylist): Grundwörter der vorigen Welle und Reihenfolge dieser.
var _previous_shown: Dictionary = {}
var _playlist_order: Array = []
## Der Mini-Boss der Welle (MiniBoss): {boss: Plan, splits: [Plan, …]}, leer ohne. Der Boss
## fällt beim Spawn heraus, die Splitter beim Treffer.
var _mini_boss: Dictionary = {}
## Splitter des Formen-Bosses, die noch stehen, und ob einer durchkam (ADR 0043).
var _splits_left := 0
var _split_leaked := false
## Das Duell hat einen Hieb an der Festung gekostet.
var _duel_hurt := false
## Art des letzten Mini-Bosses im Lauf (ClozeBoss.KIND_*): dieselbe kommt nie zweimal nacheinander.
var _last_mini_kind := ""
## Wann welcher Lückentext zuletzt drankam, über Läufe hinweg.
var _cloze_history := ClozeHistory.new()
## Der Golem des Lückentexts auf dem Feld, sonst null; er steht nicht in `_active`.
var _golem: Monster = null
## Er ist angekommen und steht, die Tafel kommt gleich.
var _golem_standing := false
## Der Golem der geplanten Welle, schon gebaut, aber versteckt und still (`_prebuild_golem`).
var _golem_spare: Monster = null
## Seit wann (ms) die Tafel des Lückentexts offen ist, -1 ohne.
var _cloze_since_ms := -1
## Das Ergebnis der Abgabe (ClozeBoss.judge), bis die Tafel geschlossen wird.
var _cloze_rows: Array = []
## Das Duell (ADR 0042): Bild, ob es läuft, wie oft je Aufgabe (Index der Auflistung) gefragt
## wurde, die letzte je Phase und die Zahl der Fragen.
var _duel: DuelStage = null
var _duel_on := false
var _duel_asked := {}
var _duel_last := {}
var _duel_rounds := 0

var _cam_base: Vector3
var _shake_left: float = 0.0
var _shake_mag: float = SHAKE_MAGNITUDE
var _rng := RandomNumberGenerator.new()

var _fortress: Node3D = null
## Die Stufe, die die Festung zeigt (`show_fortress`); ab FortressModel.CATAPULT_TIER wirft das
## Wachkatapult.
var _fortress_tier: int = -1
var _cutscene: bool = false   # läuft gerade die Ausbau-Cutscene? (unterdrückt Kamera-Wackeln)
## Die Ich-Sicht, oder null für die Iso-Kamera; die einzige Auskunft über die Sicht.
var _fp: FirstPersonView = null
## Lässt sich die Sicht in diesem Kampf wechseln? Einmal am Anfang gefragt.
var _view_selectable := false
## Die gelernten Boni des Laufs, für eine später entstehende Ich-Sicht.
var _skill_bonuses: Dictionary = {}
## Das Environment der Iso-Sicht, solange Ich-Sicht oder Kamerafahrt eine Kopie nebeln.
var _iso_env: Environment = null
## Boden, Deko und Wind des Kampfs.
var _scenery: BattleScenery
## Farben von Boden und Licht für die Unit des Laufs.
var _theme: BattleTheme
## Stellt die Sonne nach der Uhr; hält während einer Welle den Sprung auf den Morgen an.
var _sun_cycle: SunCycle
## Laufende Sturmangriffe, fliegende Pfeile und Steine: so lange wartet das Wellenende.
var _underway := 0
## Explosionen, die noch zu sehen sind: auch darauf wartet das Wellenende (`_settle`).
var _settling := 0
## Wachkatapult gelernt (Bollwerk, `auto_catapult`).
var _catapult := false
## Zeitwandler (SkillTree.monster_pace / spawn_gap_scale): Faktor auf Lauftempo und
## Spawn-Abstand. Punkte bleiben unberührt.
var _monster_pace := 1.0
var _spawn_gap_scale := 1.0
## Das Monster mit langer Antwort, auf das der nächste Spawn wartet (ADR 0026).
var _typing_monster: Monster = null
## Die Katapulte der Festung (FortressModel.catapults), erst ab FortressModel.CATAPULT_TIER.
var _catapults: Array[Node3D] = []
## Höhe (m), an der ein Fehlschuss vorbeizielt: die Körpermitte.
const ARROW_AIM_Y := 1.2
## Explosionspfeil: Größe des Knalls (Blast) und Radius (m), in dem die Nachbarn zucken.
const BLAST_SCALE := 1.0
const BLAST_FLINCH_RADIUS := 5.0
## So lange (s) ist eine Explosion zu sehen, bevor das Wellenende sie verdecken darf.
const EXPLOSION_SETTLE := 0.9
const BLAST_SETTLE := 1.2
## Wachkatapult: Wurf zufällig so lange (s) nach dem Spawn.
const CATAPULT_DELAY_MIN := 1.0
const CATAPULT_DELAY_MAX := 3.0
## Flugzeit des Steins je Meter (s) mit Grenzen; Scheitelhöhe als Anteil der Strecke.
const CATAPULT_TIME_PER_M := 0.035
const CATAPULT_TIME_MIN := 0.8
const CATAPULT_TIME_MAX := 1.5
const CATAPULT_LIFT := 0.3
## Worauf der Stein zielt: die Körpermitte, nicht die Füße.
const CATAPULT_AIM := Vector3(0.0, 1.0, 0.0)

@onready var _world := (self as Node) as Node3D
@onready var _monsters: Node3D = $Monsters
@onready var _camera: Camera3D = $CameraPivot/Camera3D
## Die Bildgröße der Iso-Kamera im Kampfblick; `zoom` teilt sie.
var _view_size := 0.0
## Hinter dem Schleier wird noch vorgewärmt (`warm_up`); solange wirkt keine Taste.
var _warming := false
## Läuft die Kamerafahrt beim Kampfstart noch (`zoom`)? Bis dahin kommt kein Monster.
var _flying := false
## Was schon vorgewärmt ist: Zauberwirkungen und WARMED_*.
var _warmed: Dictionary = {}
## Ist das Vorwärmen des Kampfstarts gelaufen? Erst danach holt ein Wellenbeginn nach.
var _warmed_start := false
## Ob das Gerüst die Eingabe freigibt (`set_input_enabled`).
var _input_enabled := false
## Seit wann die Eingabe gesperrt ist (Echtzeit, ms), -1 ohne Sperre: so lange zählt keine
## Bedenkzeit der Monster.
var _held_since_ms := -1
@onready var _end_label: Label = $UI/EndLabel
@onready var _flash: ColorRect = $UI/Flash
## Die Wahl vor der nächsten Welle, im Platz des Abschlusses (ADR 0040, Punkt 3).
@onready var _difficulty_choice: DifficultyChoice = $UI/DifficultyChoice
## Steht die Wahl seit dem Ende einer gewonnenen Welle? Dann gilt sie für die nächste.
var _choice_open := false
## Hat die letzte Welle „Meistern“ abgeschlossen (WaveStats `mastery_done`)?
var _mastery_done := false
## Ist nach der letzten Welle im Pool nichts mehr neu oder fällig (WaveStats `nothing_due`)?
var _nothing_due := false
@onready var _answer_input: LineEdit = $UI/AnswerInput
@onready var _slow_motion: SlowMotion = $SlowMotion
@onready var _fast_resolve_button: Button = $UI/FastResolveButton
@onready var _fast_resolve_confirm: ConfirmDialog = $UI/FastResolveConfirm
@onready var _view_button: Button = $UI/ViewButton
@onready var _bar_place: Control = $UI/BarPlace
@onready var _word_plates: WordPlates = $UI/WordPlates
## Fing die Ich-Sicht die Maus, als die Einstellungen aufgingen?
var _view_was_active := false
@onready var _celebration: MasteryCelebration = $UI/MasteryCelebration
@onready var _spelling: SpellingFreeze = $UI/SpellingFreeze
@onready var _spell_slots: SpellSlots = $UI/SpellSlots
@onready var _legend: Control = $UI/WordTypeLegend
@onready var _spell_banner: SpellBanner = $UI/SpellBanner
@onready var _mini_boss_banner: MiniBossBanner = $UI/MiniBossBanner
@onready var _cloze_panel: ClozePanel = $UI/ClozePanel
## Was ein Zauber aus dem Vorrat tut (ADR 0014); wie es aussieht, macht `_spell_fx`.
var _spells := SpellCaster.new()
var _spell_fx := SpellFx.new()
## Der wievielte Blitz des laufenden Donnerschlags als nächster fällt (`_strike`).
var _strike_index := 0
## Kleine Erfolge; gezeigt von der Meister-Feier.
var _badges := Badges.new()
## Tiefster HP-Stand der laufenden Welle — für das Comeback.
var _wave_low_hp := 0
## Ob die Festung in der laufenden Welle Schaden nahm (Ergebnis von `wave_cleared`).
var _wave_damaged := false
## Monster.seconds_left des Treffers, der das Feld zuletzt geleert hat (Badges.wave_won).
var _last_left := INF
## Sind die Plaketten der gewonnenen Welle schon gemeldet? _check_end kommt zweimal.
var _wave_badges_done := false
## Ist die Feier für „Meistern“ (RunRequest.mastering) in diesem Lauf schon gelaufen?
var _level_mastered := false
## Die nächste Beispiel-Plakette des Debug-Panels.
var _debug_badge := 0


func _ready() -> void:
	_rng.randomize()
	SettingsOverlay.opened.connect(_on_settings_opened)
	SettingsOverlay.closed.connect(_on_settings_closed)
	_view_selectable = RunRequest.first_person_selectable()
	_setup_view()
	# Gelände für den weitesten Blick (SceneZoom), Teilchen nur für den Kampfblick.
	_view_size = _camera.size
	var air_area := BattleScenery.visible_ground_area(_camera)
	_camera.size = BattleScenery.widest_size(_view_size)
	# Das Thema vor Boden und Ich-Sicht: beide nehmen seine Farben.
	_theme = BattleTheme.for_level(RunRequest.theme_level())
	_theme.apply($WorldEnvironment as WorldEnvironment, $Sun as DirectionalLight3D)
	GraphicsQuality.apply_environment($WorldEnvironment as WorldEnvironment)
	EventBus.graphics_quality_changed.connect(func() -> void:
			GraphicsQuality.apply_environment($WorldEnvironment as WorldEnvironment))
	_scenery = BattleScenery.new(_world, $Ground as MeshInstance3D, _camera, _theme, _rng)
	_scenery.build()
	_sun_cycle = SunCycle.attach(self, $Sun as DirectionalLight3D, $CameraPivot as Node3D)
	_scenery.add_air(air_area, func() -> bool: return _fp != null)
	_cam_base = _camera.position
	SaveCoordinator.register(_badges)
	SaveCoordinator.register(_cloze_history)
	EventBus.answer_submitted.connect(_on_answer_submitted)
	# Vor dem Gerüst verbunden: die gestockte Zeit fällt aus der Bedenkzeit, bevor es pausiert.
	EventBus.frame_stalled.connect(_on_frame_stalled)
	var debug_panel := $UI/DebugLayer/DebugPanel
	if debug_panel.has_signal("fortress_tier_selected"):
		debug_panel.fortress_tier_selected.connect(_on_debug_tier_selected)
	if debug_panel.has_signal("celebration_requested"):
		debug_panel.celebration_requested.connect(_on_debug_celebration)
	if debug_panel.has_signal("mini_boss_requested"):
		debug_panel.mini_boss_requested.connect(_on_debug_mini_boss)
	if debug_panel.has_signal("badge_requested"):
		debug_panel.badge_requested.connect(_on_debug_badge)
	if debug_panel.has_signal("level_up_requested"):
		# Nur die Kopfleiste des Gerüsts hört darauf: ihr Aufleuchten, ohne Erfahrung.
		debug_panel.level_up_requested.connect(func() -> void:
				PlayerLevel.leveled_up.emit(PlayerLevel.level, 0))
	_fast_resolve_button.pressed.connect(_on_fast_resolve_pressed)
	_fast_resolve_confirm.confirmed.connect(_fast_resolve_wave)
	_fast_resolve_confirm.cancelled.connect(_on_fast_resolve_cancelled)
	_view_button.pressed.connect(_toggle_view)
	_celebration.started.connect(_on_celebration_started)
	_celebration.finished.connect(_on_celebration_finished)
	_celebration.cut_short.connect(func(remaining_ms: int) -> void:
		for monster in _active:
			monster.spawned_at_ms -= remaining_ms)
	_spelling.started.connect(_on_spelling_started)
	_spelling.finished.connect(_on_spelling_finished)
	_cloze_panel.submitted.connect(_on_cloze_submitted)
	_cloze_panel.closed.connect(_on_cloze_closed)
	_spells.strike = _strike
	_spells.reveal_delay = _spell_fx.reveal_delay
	_spells.start_z = SPAWN_Z
	_spell_fx.settled.connect(_check_end)
	_spell_fx.veil = $UI/SpellVeil as ColorRect
	_spell_fx.shake = _shake
	_spell_fx.front_z = GOAL_Z
	_spell_fx.back_z = SPAWN_Z
	_spell_fx.half_width = LANE_HALF_WIDTH
	_spells.back_speed = _spell_fx.sweep_speed()
	_spell_fx.fortress = Vector3(0.0, 0.0, GOAL_Z + 2.0 * BattleScenery.FORTRESS_GROW)
	add_child(_spell_fx)
	_finished = true
	_set_controls(false)


func _exit_tree() -> void:
	SaveCoordinator.unregister(_badges)
	SaveCoordinator.unregister(_cloze_history)


# --- FightForm --------------------------------------------------------------------

func describe() -> Dictionary:
	return FightKinds.WAVES


## Die schwächste Unit für Scope und Tags des Laufs (FortressTier.run_tier). Ein Bonus zählt
## nur über bonus_units (ADR 0013).
func fortress_tier() -> int:
	var scope := RunRequest.scope()
	var plain := scope.filter(func(key): return not str(key).begins_with(ContentRegistry.BONUS_PREFIX))
	var scoped: Array = [] if plain.is_empty() and not scope.is_empty() \
			else ContentRegistry.lexemes_scoped(plain, RunRequest.tags())
	var units := FortressTier.unit_tiers(ContentRegistry.lexemes.values(),
			PlayerProgress.mastered_lexemes(), FortressTier.drop_of(SkillBook.bonuses()))
	return FortressTier.run_tier(scoped, units, ContentRegistry.bonus_units(RunRequest.scope()))


## Beim Start steht die Festung still da, gewachsen kommt die Ausbau-Cutscene.
func show_fortress(tier: int, grown_hp: int) -> void:
	_fortress_tier = tier
	if grown_hp > 0:
		await _play_upgrade_cutscene(tier, grown_hp)
		return
	if is_instance_valid(_fortress):
		_fortress.queue_free()
	_spawn_fortress(tier)


## Boni des Laufs, Ich-Sicht und Schwierigkeit (`carry`, sonst die des Profils). Ohne
## spielbare Aufgabe steht der Hinweis da, und Esc führt zurück.
func start_run(bonuses: Dictionary, carry: Dictionary) -> bool:
	_skill_bonuses = bonuses
	_last_mini_kind = ""
	_catapult = float(bonuses.get("auto_catapult", 0.0)) > 0.0
	_monster_pace = SkillTree.monster_pace(bonuses)
	_spawn_gap_scale = SkillTree.spawn_gap_scale(bonuses)
	_apply_typing_speed()
	if RunRequest.first_person() and _fp == null:
		_setup_first_person()
	_difficulty = clampi(int(carry.get("difficulty", UserSettings.default_difficulty())), 1, 5)
	if _nothing_playable(_generate_wave(_difficulty, 1)):
		_show_no_content()
		return false
	return true


## Die Schwierigkeit der zuletzt gespielten Welle.
func run_carry() -> Dictionary:
	return {"difficulty": _difficulty}


## Vorwärmen (FxWarmup) für den Anfang des Laufs; die feste Bildgröße der Ich-Sicht ist eine
## eigene Shader-Variante. Was erst später vorkommen kann, kommt verdeckt nach
## (`_warm_later`, `_warm_first_person`). Danach steht die Kamerafahrt an (`zoom`).
func warm_up() -> void:
	_warming = true
	_flying = true
	var xp := XpPopup.new(FxWarmup.GLYPHS)
	if _fp != null:
		xp.fix_on_screen()
	var at := FxWarmup.point_in_view(get_viewport().get_camera_3d(),
			Vector3(0.0, 1.0, VIEW_CENTER_Z))
	_celebration.warm_up(FxWarmup.GLYPHS)
	_spelling.warm_up(FxWarmup.GLYPHS)
	var extras: Array[Node3D] = [xp, Blast.new()]
	if _fp != null:
		extras.append_array(_first_person_specimens())
		_warmed[WARMED_FIRST_PERSON] = true
	elif _view_selectable:
		# Ohne Tiefentest gezeichnet: unter dem Boden ließe es sich nicht verstecken.
		var fp_xp := XpPopup.new(FxWarmup.GLYPHS)
		fp_xp.fix_on_screen()
		extras.append(fp_xp)
	if _theme.tumbleweeds:
		extras.append(Tumbleweeds.specimen())
	if _catapult:
		extras.append(CatapultStone.new())
	extras.append_array(_fresh_specimens(at))
	await FxWarmup.run(_world, at, FxWarmup.monster_defs(), extras, _fp != null)
	if _fp == null:
		# Nebel und Perspektive der Kamerafahrt sind eigene Shader-Varianten.
		_show_flight(0.0)
		for i in FLIGHT_WARM_FRAMES:
			await get_tree().process_frame
	_celebration.cool_down()
	_spelling.cool_down()
	_warming = false
	_warmed_start = true


## Pfeil der Ich-Sicht, mit Glut und Explosion, wenn sie gelernt ist.
func _first_person_specimens() -> Array[Node3D]:
	var arrow := Arrow.new()
	arrow.trail = true
	var out: Array[Node3D] = [arrow]
	if FirstPersonView.explodes_for(_skill_bonuses):
		var ember := Arrow.new()
		ember.trail = true
		ember.glowing = true
		out.append(ember)
	return out


## Was noch nicht vorgewärmt ist und in dieser Welle vorkommen kann: Zauber im Vorrat
## (ADR 0014, gekauft wird auch zwischen den Wellen) und das Zeichen des Mini-Bosses
## (ADR 0034). Merkt sie sich als vorgewärmt.
func _fresh_specimens(at: Vector3) -> Array[Node3D]:
	var fresh := PackedStringArray()
	for effect in SpellFx.stocked_effects():
		if not _warmed.has(effect):
			_warmed[effect] = true
			fresh.append(effect)
	var out := SpellFx.specimens(at, fresh)
	if not _warmed.has(WARMED_AURA) and (_wave_number > 1 or MiniBoss.due(_wave_number)):
		_warmed[WARMED_AURA] = true
		out.append(BossAura.new())
	if not _warmed.has(WARMED_DUEL) and MiniBoss.due(_wave_number):
		_warmed[WARMED_DUEL] = true
		out.append_array(DuelStage.specimens())
	return out


## Holt `_fresh_specimens` zum Wellenbeginn verdeckt nach; das Feld ist da noch leer.
func _warm_later() -> void:
	var nodes := _fresh_specimens(Vector3.ZERO)
	if not nodes.is_empty():
		FxWarmup.run_hidden(_world, get_viewport().get_camera_3d(), nodes)


## Die Aura verdeckt nachholen, wenn ein Boss früher kommt als geplant (Debug-Panel).
func _warm_later_aura() -> void:
	_warmed[WARMED_AURA] = true
	var nodes: Array[Node3D] = [BossAura.new()]
	FxWarmup.run_hidden(_world, get_viewport().get_camera_3d(), nodes)


## Beim ersten Wechsel in die Ich-Sicht ihren Pfeil verdeckt nachholen.
func _warm_first_person() -> void:
	if _warmed.has(WARMED_FIRST_PERSON):
		return
	_warmed[WARMED_FIRST_PERSON] = true
	FxWarmup.run_hidden(_world, _fp.camera, _first_person_specimens())


func expect_intro() -> void:
	_flying = true


func intro_time() -> float:
	return FLIGHT_TIME


## Beim Kampfstart die Kamerafahrt (`k` aus dem Maßstab zurückgerechnet), sonst rückt die
## Iso-Kamera heran; die Ich-Sicht bleibt, wo sie ist.
func zoom(factor: float) -> void:
	if not _flying:
		_camera.size = _view_size / factor
		return
	var k := inverse_lerp(SceneZoom.FROM, 1.0, factor)
	# SceneZoom bremst kubisch; die Fahrt rechnet mit der Zeit und bremst selbst.
	var t := 1.0 - pow(1.0 - clampf(k, 0.0, 1.0), 1.0 / 3.0)
	if _fp != null:
		_fp.set_active(false)
		_fp.fly(t)
	else:
		_show_flight(t)
	if k >= 1.0:
		_flying = false
		_camera.position = _cam_base
		if _fp != null:
			_fp.set_active(_input_enabled)
		elif _iso_env != null:
			($WorldEnvironment as WorldEnvironment).environment = _iso_env
			_iso_env = null
		intro_done.emit()


## Die Kamerafahrt der Draufsicht bei `t`, im Nebel (BattleScenery.flight_view).
func _show_flight(t: float) -> void:
	var world := $WorldEnvironment as WorldEnvironment
	if _iso_env == null:
		_iso_env = world.environment
		world.environment = BattleScenery.flight_environment(_iso_env)
	BattleScenery.flight_view($CameraPivot as Node3D, _camera, $Sun as DirectionalLight3D,
			world.environment, _view_size, t)


func set_input_enabled(on: bool) -> void:
	if on == _input_enabled:
		return
	_input_enabled = on
	# Die Tafel hält die Zeit selbst an; ihre Dauer zählt _on_cloze_closed.
	if _cloze_since_ms >= 0:
		_cloze_panel.set_locked(not on)
		_held_since_ms = -1
		return
	if _duel_on:
		_duel.set_locked(not on)
		_held_since_ms = -1
		return
	if not on:
		_held_since_ms = Time.get_ticks_msec()
		_set_controls(false)
		return
	# Die gesperrte Zeit zählt nicht als Bedenkzeit.
	if _held_since_ms >= 0:
		var duration := Time.get_ticks_msec() - _held_since_ms
		for monster in _active:
			monster.spawned_at_ms += duration
	_held_since_ms = -1
	_set_controls(not _finished)


## Was die Welle hinter sich hat; dazu, was nur der Wellenkampf beim Rasten ablegt (ADR 0020,
## Nachtrag, Punkt 3): tiefster Stand, Zauber der Welle und Knochenhaufen. Läuft sie im
## Zeitraffer aus, ist nichts mehr übrig.
func open_wave() -> Dictionary:
	var played: Array = []
	for task in _wave_played_tasks:
		played.append(task)
	var open := {
		"remaining": 0 if _fast_resolving else maxi(0, _total - _spawned) + _active.size(),
		"total": _total,
		"correct": _wave_correct,
		"missed": _wave_leaked,
		"score": GameState.score - _score_at_start,
		"xp": _wave_xp,
		"damaged": _wave_damaged,
		"played": played,
		"low_hp": _wave_low_hp,
		"pace": _spells.wave_pace,
		"alts": _spells.wave_alts,
		"damage": _spells.wave_damage,
		"rush": _spells.wave_rush,
		"bones": _spells.bones_left,
		"bones_hold": _spells.bones_hold,
		"piles": _spells.piles.map(func(pile: Dictionary) -> Array:
			return [pile["at"].x, pile["at"].z]),
	}
	var boss := _mini_boss_left()
	if not boss.is_empty():
		open["mini_boss"] = boss
	return open


## Der Mini-Boss, der noch nicht besiegt ist, für das Rasten: { kind, id } mit der Text-Id des
## Lückentexts oder dem Wort des Formen-Bosses; {} ohne. Der Formen-Boss ist besiegt, sobald er
## zersprungen ist, der Lückentext, sobald er gebucht ist.
func _mini_boss_left() -> Dictionary:
	if _mini_boss.has("cloze"):
		return {"kind": ClozeBoss.KIND_CLOZE, "id": str(_mini_boss["cloze"].get("id", ""))}
	if _mini_boss.has("splits"):
		return {"kind": ClozeBoss.KIND_FORMS, "id": str(_mini_boss.get("word", ""))}
	if _mini_boss.has("duel"):
		return {"kind": DuelBoss.KIND, "id": "",
				"hp": _duel.hp if _duel_on else int(_mini_boss.get("hp", DuelStage.HP))}
	return {}


## Auflösung und Pause wie im Gerüst vorgegeben; der Abschluss nennt die Schwierigkeit.
func presentation() -> Dictionary:
	return {"stats": {"difficulty": _difficulty, "mastery_done": _mastery_done,
			"nothing_due": _nothing_due}}


func slot_content(slot: StringName) -> Control:
	return _difficulty_choice if slot == SLOT_NEXT_WAVE else null


func bar_place() -> Control:
	return _bar_place


func is_typing() -> bool:
	return _answer_input.is_typing() or (_duel_on and _duel.is_typing())


## Feier, Standbild und Ausbau geben den Baum selbst wieder frei; der Zeitraffer und seine
## Rückfrage laufen ohne Pause zu Ende.
func is_busy() -> bool:
	return _cutscene or _fast_resolving or _fast_resolve_confirm.visible \
			or _celebration.is_busy() or _celebration.is_playing() or _spelling.is_busy() \
			or _cloze_since_ms >= 0


## Spawns und Zeitlupe enden; was noch läuft, bucht nichts mehr.
func stop_wave() -> void:
	_finished = true
	_wave_gen += 1
	_fast_resolve_confirm.hide()
	_slow_motion.stop()
	_close_cloze()
	_stop_duel()
	_set_controls(false)


## Eingabe, Knöpfe und der Mausfang der Ich-Sicht; im Zeitraffer wird nur noch gelaufen.
func _set_controls(on: bool) -> void:
	# Im Duell gehört die Eingabe dem Duell (DuelStage).
	var typing := on and not _fast_resolving and not _duel_on
	_answer_input.visible = typing
	_fast_resolve_button.disabled = not typing
	_view_button.disabled = not typing
	_set_view_active(on and not _duel_on)


## Festung aus dem KayKit Medieval Hexagon Pack (CC0, Kay Lousberg), siehe FortressModel.
const FORTRESS_SCALE := FortressModel.SCALE
const WALL_YAW := FortressModel.WALL_YAW   # für battle_theme_lab

## Baut die Festung zur Stufe (0..4) neu auf; die Mauerfront ist die Ziel-Linie der Monster.
func _spawn_fortress(tier: int) -> void:
	var fort := Node3D.new()
	fort.name = "Fortress"
	add_child(fort)
	_fortress = fort
	print("[FORTRESS] Stufe %d (+%d HP)" % [tier, FortressTier.health_bonus(tier)])
	FortressModel.build(fort, tier, GOAL_Z, _scenery.ground_y, FortressModel.SCALE,
			_theme.fortress_wear)
	_catapults = FortressModel.catapults(fort)


## Baut die Festung mit kurzem Bau-Effekt neu auf. Nur das Bild.
func _rebuild_fortress(tier: int) -> void:
	if is_instance_valid(_fortress):
		_fortress.queue_free()
	_spawn_fortress(tier)
	_spawn_explosion(Vector3(0.0, 1.5, GOAL_Z + 2.0 * BattleScenery.FORTRESS_GROW), Color(1.0, 0.9, 0.4), 2.0)


## Cutscene beim Festungsausbau: Zoom, Blitz, Banner, zurück. Ohne Kamera-Wackeln.
func _play_upgrade_cutscene(tier: int, bonus: int) -> void:
	_rebuild_fortress(tier)
	# Überlappende Cutscenes vermeiden: nur die erste inszeniert, weitere bauen still um.
	if _cutscene:
		return
	_cutscene = true
	_shake_left = 0.0                 # laufendes Wackeln stoppen, sonst kämpft es mit der Fahrt
	if _fp != null:
		# Ich-Sicht: keine Fahrt, Blitz und Banner stehen so lange wie die Fahrt der Iso-Kamera.
		_fp.shake(Vector2.ZERO)
		_spawn_explosion(Vector3(0.0, 2.0, GOAL_Z + 2.0 * BattleScenery.FORTRESS_GROW), Color(1.0, 0.85, 0.3), 3.0)
		_show_upgrade_banner(tier, bonus)
		await get_tree().create_timer(2.4, false).timeout
		_cutscene = false
		return

	var pivot := $CameraPivot as Node3D
	var pivot_base := pivot.position
	var size_base := _camera.size
	# Ziel: Festungsmitte im Bild, deutlich herangezoomt (kleinere ortho-Größe = näher).
	var focus := Vector3(0.0, pivot_base.y, GOAL_Z + 3.0 * BattleScenery.FORTRESS_GROW)

	_spawn_explosion(Vector3(0.0, 2.0, GOAL_Z + 2.0 * BattleScenery.FORTRESS_GROW), Color(1.0, 0.85, 0.3), 3.0)
	_show_upgrade_banner(tier, bonus)

	var tw_in := create_tween()
	tw_in.set_parallel(true)
	tw_in.tween_property(pivot, "position", focus, 0.7).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	tw_in.tween_property(_camera, "size", size_base * minf(0.42 * BattleScenery.FORTRESS_GROW, 1.0), 0.7).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	await tw_in.finished
	await get_tree().create_timer(1.1, false).timeout

	var tw_out := create_tween()
	tw_out.set_parallel(true)
	tw_out.tween_property(pivot, "position", pivot_base, 0.6).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tw_out.tween_property(_camera, "size", size_base, 0.6).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	await tw_out.finished

	_cutscene = false


## Blendet für die Ausbau-Cutscene ein gerahmtes Banner ein (steigt auf + blendet aus).
func _show_upgrade_banner(tier: int, bonus: int) -> void:
	var panel := PanelContainer.new()
	panel.anchor_left = 0.5
	panel.anchor_right = 0.5
	panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	panel.grow_vertical = Control.GROW_DIRECTION_END
	panel.offset_top = 110.0
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	($UI as CanvasLayer).add_child(panel)

	var label := Label.new()
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", 40)
	label.add_theme_color_override("font_color", Color(1.0, 0.85, 0.35))
	label.text = "🏰 Festung ausgebaut!\nStufe %d · +%d HP" % [tier, bonus]
	panel.add_child(label)

	panel.modulate = Color(1, 1, 1, 0)
	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(panel, "modulate:a", 1.0, 0.3)
	tw.tween_property(panel, "offset_top", 90.0, 0.3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.chain().tween_interval(1.0)
	tw.chain().tween_property(panel, "modulate:a", 0.0, 0.4)
	tw.chain().tween_callback(panel.queue_free)


## Debug-Panel: zeigt eine Ausbaustufe, ohne die Stufe des Laufs zu ändern.
func _on_debug_tier_selected(tier: int) -> void:
	_rebuild_fortress(tier)


func _place_prop(parent: Node3D, name: String, pos: Vector3, yaw_deg: float, scale := Vector3.ONE) -> void:
	BattleScenery.place_model(parent, "%s.gltf" % name, pos, yaw_deg, scale)




func _setup_view() -> void:
	BattleScenery.setup_view($CameraPivot as Node3D, _camera, $Sun as DirectionalLight3D)


## Knochenhaufen: wer hineinläuft, bleibt stehen.
func _physics_process(_delta: float) -> void:
	for hit: Array in _spells.block(_active):
		_spell_fx.pile_hit(hit[1])
	if _golem != null and not _golem_standing \
			and _golem.position.z >= SPAWN_Z + ClozeBoss.RUN_DISTANCE:
		_golem_stops()


func _process(delta: float) -> void:
	if _cutscene:
		return
	if _shake_left <= 0.0:
		return
	_shake_left = max(0.0, _shake_left - delta)
	var offset := Vector2.ZERO
	if _shake_left > 0.0:
		var mag := _shake_mag * (_shake_left / SHAKE_DURATION)
		offset = Vector2(randf_range(-mag, mag), randf_range(-mag, mag))
	if _fp != null:
		_fp.shake(offset)
	else:
		_camera.position = _cam_base + Vector3(offset.x, offset.y, 0.0)


## Ziffern zaubern, V wechselt die Sicht, F löst schnell auf, nur bei geschlossener Eingabe
## (Strg+F immer). Esc führt das Gerüst.
func _input(event: InputEvent) -> void:
	# Auf der Tafel des Lückentexts und im Duell sind Ziffern und Buchstaben Eingabe.
	if _cloze_since_ms >= 0 or _duel_on:
		return
	var slot := spell_key(event)
	if slot >= 0 and not _answer_input.is_typing():
		get_viewport().set_input_as_handled()
		_use_spell(slot)
		return
	if view_key(event) and not _answer_input.is_typing():
		get_viewport().set_input_as_handled()
		_toggle_view()
		return
	var fast := fast_resolve_key(event)
	if fast != 0 and (fast == 2 or not _answer_input.is_typing()):
		get_viewport().set_input_as_handled()
		_on_fast_resolve_key()


## Platz des Zaubervorrats zu `event`: Ziffern 1–9 als 0–8, sonst -1.
static func spell_key(event: InputEvent) -> int:
	var key := event as InputEventKey
	if key == null or not key.pressed or key.echo:
		return -1
	if key.keycode >= KEY_1 and key.keycode <= KEY_9:
		return key.keycode - KEY_1
	if key.keycode >= KEY_KP_1 and key.keycode <= KEY_KP_9:
		return key.keycode - KEY_KP_1
	return -1


## Setzt den Zauber auf Platz `index` ein (ADR 0014), nur solange gekämpft wird. Hätte er
## nichts bewirkt, bleibt er im Vorrat und der Platz zittert.
func _use_spell(index: int) -> void:
	if index >= Inventory.slot_count():
		return
	if _finished or _fast_resolving or _warming or not _input_enabled \
			or _celebration.is_busy() or _spelling.is_busy():
		return
	var id := str(Inventory.slot(index).get("id", ""))
	var spell := ContentRegistry.get_entry("spells", id)
	var to_come := maxi(0, _total - _spawned)
	if spell.is_empty() or not _spells.can_cast(spell, _active, to_come):
		_spell_slots.refuse(index)
		return
	Inventory.take(index)
	# Vor der Wirkung, damit die Spur den Zauber vor seinen Folgen führt.
	EventBus.spell_activated.emit(id)
	_spell_slots.pulse(index)
	_spell_banner.play(spell)
	_spell_fx.play(spell, _active)
	_strike_index = 0
	_spells.cast(spell, _active, to_come)


## Donnerschlag: das Monster ist erledigt, nicht beantwortet, wie beim Katapult. Vom Feld
## ist es sofort; das Wellenende wartet auf den Blitz (`_underway`).
func _strike(monster: Monster) -> void:
	if not _active.has(monster):
		return
	_active.erase(monster)
	monster.halt()
	EventBus.monster_struck.emit(monster.task)
	_underway += 1
	_spell_fx.bolt(monster, _strike_index, func() -> void:
		_underway -= 1
		if is_instance_valid(monster):
			for other in _active:
				if other.position.distance_to(monster.position) <= BLAST_FLINCH_RADIUS:
					other.flinch(monster.global_position)
			monster.queue_free()
		_check_end())
	_strike_index += 1


## Nimmt ein Monster unbeantwortet vom Feld (Katapult): ohne Lernstand, Erfahrung, Punkte.
func _dismiss(monster: Monster) -> void:
	_active.erase(monster)
	monster.halt()
	_blast_at(monster)
	monster.queue_free()


## Die Ich-Sicht fängt die Maus nur, solange gekämpft wird.
func _set_view_active(on: bool) -> void:
	if _fp != null:
		_fp.set_active(on)


## Das Spiel hat gestockt (das Gerüst pausiert): die gestockte Zeit zählt nicht als
## Bedenkzeit.
func _on_frame_stalled(ms: int) -> void:
	if not _input_enabled or _finished:
		return
	for monster in _active:
		monster.spawned_at_ms += ms


func _on_settings_opened() -> void:
	_view_was_active = _fp != null and _fp.is_active()
	_set_view_active(false)


## Die Zeit in den Einstellungen zählt nicht als Bedenkzeit; bei gesperrter Eingabe rechnet
## `set_input_enabled` sie ab.
func _on_settings_closed(duration_ms: int) -> void:
	if _input_enabled:
		for monster in _active:
			monster.spawned_at_ms += duration_ms
	_set_view_active(_view_was_active)
	_apply_typing_speed()


## Zeitlupe beim Tippen: aus den Skills oder Stillstand.
func _apply_typing_speed() -> void:
	_slow_motion.apply_skills(_skill_bonuses)
	if UserSettings.typing_standstill():
		_slow_motion.stand_still()


## „Schnell auflösen“ fragt erst nach. Solange die Frage steht, ist die Eingabe weg, sonst
## holte sie sich den Fokus und Enter. Das Spiel läuft dabei weiter.
func _on_fast_resolve_pressed() -> void:
	if _finished or _fast_resolving:
		return
	_answer_input.visible = false
	_set_view_active(false)
	_fast_resolve_confirm.ask("Schnell auflösen?",
			"Die übrigen Monster laufen im Zeitraffer durch und treffen die Festung wie sonst "
			+ "auch. Ihre Aufgaben zählen als nicht gewusst und werden danach aufgelöst.",
			"Auflösen")


## Ob `event` „Schnell auflösen“ fragt: 2 für Strg+F, 1 für das nackte F, sonst 0.
static func fast_resolve_key(event: InputEvent) -> int:
	var key := event as InputEventKey
	if key == null or not key.pressed or key.echo or key.keycode != KEY_F \
			or key.alt_pressed or key.shift_pressed or key.meta_pressed:
		return 0
	return 2 if key.ctrl_pressed else 1


## Die Taste wirkt nur, wenn der Knopf gerade drückbar wäre und nicht schon gefragt wird.
func _on_fast_resolve_key() -> void:
	if not _fast_resolve_button.visible or _fast_resolve_button.disabled \
			or _fast_resolve_confirm.visible or _warming or _cutscene \
			or get_tree().paused:
		return
	_on_fast_resolve_pressed()


func _on_fast_resolve_cancelled() -> void:
	if _input_enabled and not _finished and not _fast_resolving:
		_set_controls(true)


## Spult den Rest der Welle vor und tut sonst nichts: jedes Monster kommt über den
## gewohnten Weg an, mit vollem Schaden. Das Tempo setzt _finish_wave zurück.
func _fast_resolve_wave() -> void:
	if _finished or _fast_resolving:
		return
	_fast_resolving = true
	# Ich-Sicht: die Frage hat die Maus freigegeben, zurück zum Laufen.
	_set_controls(_input_enabled)
	EventBus.wave_fast_resolved.emit(maxi(0, _total - _spawned), _active.size())
	_slow_motion.fast_forward()


## Startet die Welle `number`, nach einer gewonnenen mit der Stufe aus der Wahl. `carry`
## (FightForm.start_wave) setzt eine gerastete fort.
func start_wave(number: int, carry: Dictionary) -> void:
	if _choice_open:
		_difficulty = clampi(_difficulty_choice.level(), 1, 5)
		_choice_open = false
	_wave_number = number
	_wave_gen += 1
	var gen := _wave_gen
	_clear_active_monsters()
	_total = 0
	_spawned = 0
	_finished = false
	_no_content = false
	_wave_correct = 0
	_wave_leaked = 0
	_previous_shown = _wave_shown.duplicate()
	_wave_shown.clear()
	_intro.new_wave()
	_wave_open = 0
	_wave_endings = 0
	_open_from = 0
	_wave_leaked_tasks.clear()
	_wave_played_tasks.clear()
	_score_at_start = GameState.score
	_wave_xp = 0
	_mastery_done = false
	_nothing_due = false
	_held_since_ms = -1
	_end_label.visible = false
	_fast_resolving = false
	_held_answers.clear()
	# Ein Pfeil zu einem Monster mit Standbild kann die Feier über das Wellenende gehalten haben.
	_spelling_due.clear()
	_celebration.release()
	_badges.new_wave()
	_wave_low_hp = GameState.fortress_health
	_wave_damaged = false
	_last_left = INF
	_wave_badges_done = false
	_fast_resolve_button.visible = true
	_spells.reset_wave()
	_spell_fx.haze(false)
	_spell_fx.clear_piles()
	_spell_slots.visible = true
	_view_button.visible = _view_selectable
	_set_controls(_input_enabled)
	if _warmed_start:
		_warm_later()

	GameState.current_wave = "procedural_%d" % _wave_number
	GameState.wave_number = _wave_number
	# Tempo = Schwierigkeit × profilweite Grund-Geschwindigkeit (Barrierefreiheit / Grundtempo).
	_generator.speed_scale = _difficulty_to_speed(_difficulty) * UserSettings.base_speed()
	_generator.damage_scale = WaveGenerator.wave_damage_scale(_wave_number)
	var spawns := _generate_wave(_difficulty, _wave_number)
	# `start_run` hat den Pool geprüft; ist er seither leer, endet die Welle ohne Monster.
	if _nothing_playable(spawns):
		push_warning("WaveForm: keine spielbare Aufgabe im Pool, Welle %d leer" % _wave_number)
		EventBus.wave_totals.emit(0)
		_check_end.call_deferred()
		return
	_plan_playlist(spawns)
	for entry in spawns:
		_total += int(entry.get("count", 0))
	# Die Aufzählung jetzt, nicht beim ersten Spawn: der stünde sonst kurz still.
	_generator.candidates(spawns[0].get("task_pool", {}))
	# Eine gerastete Welle bringt ihn wieder, solange er nicht besiegt war (ADR 0034, Punkt 5).
	var resumed: Dictionary = carry.get("mini_boss", {}) if carry.get("mini_boss") is Dictionary \
			else {}
	_mini_boss = {}
	if MiniBoss.due(_wave_number) and (carry.is_empty() or not resumed.is_empty()):
		var pool: Dictionary = spawns[-1].get("task_pool", {})
		# Abgewählt gilt ab der nächsten Mini-Boss-Welle, auch in einem gerasteten Lauf (ADR 0043).
		var kinds := RunRequest.mini_boss_kinds()
		var kind := str(resumed.get("kind", ""))
		if not kind.is_empty() and kind in kinds:
			_mini_boss = _plan_mini_boss(pool, kind, str(resumed.get("id", "")))
		if _mini_boss.is_empty() and not kinds.is_empty():
			_mini_boss = _plan_mini_boss(pool, "", "", kinds)
		if _mini_boss.has("duel") and resumed.has("hp"):
			_mini_boss["hp"] = clampi(int(resumed["hp"]), 1, DuelStage.HP)
	if not carry.is_empty():
		_continue_wave(carry, spawns)
	if not _mini_boss.is_empty():
		# Die Welle gehört ihm allein: keine gewöhnlichen Monster.
		for entry in spawns:
			entry["count"] = 0
		spawns[-1]["mini_boss"] = true
		# Jede Lücke zählt wie ein Monster, der Golem selbst nicht.
		_total = _spawned + ((_mini_boss["gaps"] as Array).size() if _mini_boss.has("gaps") else 1)
		_prebuild_golem()
	# Kein Sprung auf den Morgen, solange Monster laufen (_finish_wave gibt ihn frei).
	if _sun_cycle != null:
		_sun_cycle.hold = true
	EventBus.wave_totals.emit(_total)
	var lead := INF
	for entry in spawns:
		lead = minf(lead, float(entry.get("interval", 2.0)))
	for entry in spawns:
		_run_spawn_batch(entry, gen, lead)


## Setzt eine gerastete Welle fort (ADR 0020): es kommen nur ihre übrigen Monster, ihr
## Abschluss zählt weiter, wo er stand. Die erledigten gelten als erschienen (`_spawned`).
## `carry` mit den Feldern von `open_wave`.
func _continue_wave(carry: Dictionary, spawns: Array) -> void:
	var remaining := maxi(1, int(carry.get("remaining", 1)))
	_total = maxi(remaining, int(carry.get("total", remaining)))
	_spawned = _total - remaining
	_open_from = _spawned
	_wave_endings = 0
	spawns[0]["count"] = remaining
	_wave_correct = int(carry.get("correct", 0))
	_wave_leaked = int(carry.get("missed", 0))
	_wave_damaged = _wave_leaked > 0
	_score_at_start = GameState.score - int(carry.get("score", 0))
	_wave_xp = int(carry.get("xp", 0))
	_wave_low_hp = mini(_wave_low_hp, int(carry.get("low_hp", _wave_low_hp)))
	_spells.wave_pace = clampf(float(carry.get("pace", 1.0)), 0.0, 1.0)
	_spells.wave_alts = bool(carry.get("alts", false))
	_spells.wave_damage = clampf(float(carry.get("damage", 1.0)), 0.0, 1.0)
	_spells.wave_rush = maxf(1.0, float(carry.get("rush", 1.0)))
	_spells.bones_left = maxi(0, int(carry.get("bones", 0)))
	_spells.bones_hold = float(carry.get("bones_hold", _spells.bones_hold))
	for at in carry.get("piles", []):
		if at is Array and at.size() == 2:
			var spot := Vector3(float(at[0]), 0.0, float(at[1]))
			_spells.piles.append({"at": spot, "held": []})
			_spell_fx.pile(spot, false)
	if _spells.wave_pace < 1.0:
		_spell_fx.haze(true)
	for task in carry.get("played", []):
		if task is Dictionary:
			_wave_played_tasks.append(task)
			if bool(task.get("leaked", false)):
				_wave_leaked_tasks.append(task)


## Der Mini-Boss der Welle: eine Art aus `kinds`, zufällig, aber nicht wie der letzte
## (ClozeBoss.pick_kind); {} wenn keiner passt. `only`: nur diese Art, auch abgewählt
## (Debug-Panel, gerastete Welle), `prefer`: Wort oder Text-Id des Bosses einer gerasteten Welle, wenn er noch passt.
## Gerechnet zu Wellenbeginn: Punkte und Erfahrung folgen dem Stand von da.
func _plan_mini_boss(pool: Dictionary, only := "", prefer := "",
		kinds: Array = MiniBoss.KINDS) -> Dictionary:
	var listing := _generator.listing(pool, _wave_shown, -1, _intro)
	var plans := {}
	var wanted := func(kind: String) -> bool:
		return kind == only if not only.is_empty() else kind in kinds
	if wanted.call(ClozeBoss.KIND_FORMS):
		plans[ClozeBoss.KIND_FORMS] = _plan_forms_boss(listing, prefer)
	if wanted.call(ClozeBoss.KIND_CLOZE):
		plans[ClozeBoss.KIND_CLOZE] = _plan_cloze_boss(listing, prefer)
	if wanted.call(DuelBoss.KIND):
		plans[DuelBoss.KIND] = _plan_duel_boss(listing)
	var available := plans.keys().filter(func(kind) -> bool: return not plans[kind].is_empty())
	var kind := ClozeBoss.pick_kind(available, _last_mini_kind, _rng)
	if kind.is_empty():
		return {}
	_last_mini_kind = kind
	return plans[kind]


## Pläne für Boss und Splitter (MiniBoss.choose), {} wenn kein Wort passt.
func _plan_forms_boss(listing: Array, prefer := "") -> Dictionary:
	var choice := MiniBoss.choose(listing, {}, prefer)
	if choice.is_empty():
		return {}
	var boss := _mini_plan(listing, int(choice["boss"]), Monster.MINI_BOSS)
	var splits: Array = []
	for i in choice["splits"]:
		var plan := _mini_plan(listing, int(i), Monster.MINI_SPLIT)
		if not plan.is_empty():
			splits.append(plan)
	if boss.is_empty() or splits.size() < MiniBoss.MIN_SPLITS:
		return {}
	boss["monster_def"] = _mini_boss_def(boss["monster_def"])
	boss["damage"] = maxi(1, roundi(int(boss["damage"]) * MiniBoss.DAMAGE_FACTOR))
	return {"boss": boss, "splits": splits,
			"word": str(listing[int(choice["boss"])]["source"].get("id", ""))}


func _mini_plan(listing: Array, index: int, role: String) -> Dictionary:
	var plan := _generator.plan(listing[index])
	if plan.is_empty():
		return {}
	plan["task"]["pick"] = WaveGenerator.pick_reason(listing, index, false, float(plan["net"]),
			int(listing[index].get("due_at", 0)))
	plan["task"]["mini_boss"] = role
	return plan


## Pläne für den Lückentext (ADR 0041): der Text (ClozeBoss.choose), je Lücke der Plan ihrer
## Aufgabe und der Golem, der ihn bringt; {} wenn kein Text ganz in den Pool passt.
func _plan_cloze_boss(listing: Array, prefer := "") -> Dictionary:
	var texts := ContentRegistry.all("cloze")
	var same := texts.filter(func(text: Dictionary) -> bool:
		return not prefer.is_empty() and str(text.get("id", "")) == prefer)
	var choice := ClozeBoss.choose(same, listing)
	if choice.is_empty():
		choice = ClozeBoss.choose(texts, listing, _cloze_history.shown())
	if choice.is_empty():
		return {}
	var gaps: Array = []
	for i in choice["indices"]:
		var plan := _generator.plan(listing[int(i)])
		if plan.is_empty():
			return {}
		gaps.append(plan)
	var def := ContentRegistry.get_entry("monsters", ClozeBoss.MONSTER_ID)
	if def.is_empty():
		def = (gaps[0]["monster_def"] as Dictionary).duplicate()
		def["model_scale"] = float(def.get("model_scale", 1.0)) * ClozeBoss.FALLBACK_SCALE
	var golem := {"monster_def": def,
			"task": {"prompt": "Lückentext", "mini_boss": Monster.MINI_CLOZE}}
	return {"cloze": choice["cloze"], "gaps": gaps, "golem": golem}


## Das Duell (ADR 0042, Punkt 3): die Auflistung und darin die Aufgaben je Phase
## (DuelBoss.tasks); die Pläne entstehen erst beim Fragen. {} ohne genug Aufgaben.
func _plan_duel_boss(listing: Array) -> Dictionary:
	var tasks := DuelBoss.tasks(listing)
	if tasks.is_empty():
		return {}
	return {"duel": true, "listing": listing, "pick": tasks["pick"], "type": tasks["type"],
			"hp": DuelStage.HP}


## Das Modell des Bosses; fehlt es im game-Pack, das gewöhnliche, nur größer.
static func _mini_boss_def(fallback: Dictionary) -> Dictionary:
	var def := ContentRegistry.get_entry("monsters", MiniBoss.MONSTER_ID)
	if not def.is_empty():
		return def
	def = fallback.duplicate()
	def["model_scale"] = float(def.get("model_scale", 1.0)) * MiniBoss.FALLBACK_SCALE
	return def


## Testliste: die Reihenfolge der Wörter in dieser Welle (TestPlaylist). Eine neue Runde
## beginnt nur an einer Wellengrenze, wenn der Beutel leer ist.
func _plan_playlist(spawns: Array) -> void:
	_playlist_order = []
	if not RunRequest.is_test() or spawns.is_empty():
		return
	var words := {}
	for c in _generator.candidates(spawns[0].get("task_pool", {})):
		var source := str(c["source"].get("id", ""))
		if not words.has(source):
			words[source] = []
		words[source].append(c["learnable_id"])
	var list := RunRequest.test_list()
	var round_start := int(list.get("round_started_at", 0))
	var open := TestPlaylist.unplayed(words, PlayerProgress.last_seen_at,
			PlayerProgress.last_correct, round_start)
	if open.is_empty() or round_start <= 0:
		list["round_started_at"] = int(Time.get_unix_time_from_system())
		RunRequest.update_test(TestLists.store(list, PlayerProgress.player_id))
		open = words.keys()
	_playlist_order = TestPlaylist.wave_order(open, words.keys(), _previous_shown)


## Schwierigkeit 1..5 → Tempo-Faktor 0.6 .. 1.4 auf die Basis-Geschwindigkeit.
func _difficulty_to_speed(difficulty: int) -> float:
	return 0.6 + 0.2 * float(clampi(difficulty, 1, 5) - 1)


## Die Spawn-Batches einer Welle: Array von {count, interval (s), task_pool}.
func _generate_wave(difficulty: int, wave_number: int) -> Array:
	# Je Welle ein Monster mehr, je Stufe über/unter 3 zwei mehr/weniger, mindestens 2.
	var count := maxi(2, 2 + wave_number + (difficulty - 3) * 2)
	var interval := maxf(1.5, 4.0 - 0.3 * difficulty)  # härter ⇒ schnellere Folge
	interval *= _spawn_gap_scale
	return [{
		"count": count,
		"interval": interval,
		# Dieselbe Funktion fragen die Menüs, damit Pool und Sperre nicht auseinanderlaufen.
		"task_pool": RunRequest.task_pool(),
	}]


## True, wenn kein Batch der Welle eine spielbare Aufgabe hergibt.
func _nothing_playable(spawns: Array) -> bool:
	for entry in spawns:
		if _generator.has_playable(entry.get("task_pool", {})):
			return false
	return true


## Nichts zu spielen: Hinweis statt Kampf, ohne _finish_wave (keine Welle zu verbuchen).
func _show_no_content() -> void:
	_no_content = true
	_finished = true
	_set_controls(false)
	_fast_resolve_button.visible = false
	_view_button.visible = false
	_end_label.text = "Keine spielbaren Aufgaben.\n\nFilter prüfen oder über „Inhalte“\neinen Vokabel-Pack installieren.\n\n[Esc] zurück ins Menü"
	_end_label.visible = true
	push_warning("WaveForm: keine spielbare Aufgabe im Pool, kein Lauf")


## Entfernt noch aktive Monster vom Feld.
func _clear_active_monsters() -> void:
	for monster in _active:
		if is_instance_valid(monster):
			monster.queue_free()
	_active.clear()
	_close_cloze()
	if _golem != null and is_instance_valid(_golem):
		_golem.queue_free()
	_golem = null
	_golem_standing = false
	if _golem_spare != null and is_instance_valid(_golem_spare):
		_golem_spare.queue_free()
	_golem_spare = null


## Coroutine; `gen` bindet sie an ihre Welle, eine neue Welle bricht sie ab. `lead` (s): der
## kleinste Abstand der Welle; um ihn kommt der erste Spawn nach der Kamerafahrt früher.
func _run_spawn_batch(entry: Dictionary, gen: int, lead: float) -> void:
	var count := int(entry.get("count", 0))
	var interval := float(entry.get("interval", 2.0))
	var gap := 0.0
	# Der Mini-Boss kommt als letzter, nach demselben Abstand.
	var boss := bool(entry.get("mini_boss", false))
	for i in count + (1 if boss else 0):
		# In der Baum-Pause steht der Timer; im Physiktakt holt er nach einem Stocken nur so
		# viel nach wie die Monster (max_physics_steps_per_frame).
		var flew := _flying
		if flew:
			await intro_done
		else:
			await get_tree().create_timer(interval, false, true).timeout
			flew = _flying
			if flew:
				await intro_done
		if flew and interval > lead:
			await get_tree().create_timer(interval - lead, false, true).timeout
		var waited := interval
		while waited < gap and _typing_monster in _active:
			await get_tree().create_timer(TYPING_POLL, false, true).timeout
			waited += TYPING_POLL
		if _finished or not is_inside_tree() or gen != _wave_gen:
			return
		if boss and i == count:
			gap = await _spawn_mini_boss(gen)
		else:
			gap = _spawn(entry)


## Gibt zurück, wie lange der nächste Spawn mindestens warten soll (Tippzeit, ADR 0026).
func _spawn(entry: Dictionary) -> float:
	# Sichtbare Grundwörter ausschließen: dieselbe Vokabel nie zweimal auf dem Feld.
	var active_sources := {}
	for m in _active:
		active_sources[str(m.task.get("source_id", ""))] = true
	var plan: Dictionary = _generator.pick(entry.get("task_pool", {}), active_sources, _wave_shown,
			_playlist_order, _open_due(), _intro, _endings_allowed())
	if plan.is_empty():
		# Kein Plan heißt „nichts Spielbares im Pool“ (pick() lässt die active_sources-Sperre
		# zuletzt fallen). Der Spawn fällt aus dem Soll, sonst wartete _check_end() ewig.
		push_warning("WaveForm: keine spielbare Aufgabe für Pool %s" % str(entry.get("task_pool", {})))
		_total = maxi(0, _total - 1)
		EventBus.wave_totals.emit(_total)
		_check_end()
		return 0.0

	var monster := _spawn_plan(plan,
			Vector3(randf_range(-LANE_HALF_WIDTH, LANE_HALF_WIDTH), 0.0, SPAWN_Z))
	_typing_monster = monster if float(plan.get("gap", 0.0)) > 0.0 else null
	return float(plan.get("gap", 0.0)) * _spawn_gap_scale


## Der Mini-Boss der Welle (MiniBoss): erst angekündigt, mit Banner, Grollen und seinem
## Zeichen am Spawnpunkt, nach MiniBoss.ANNOUNCE_LEAD kommt er daraus hervor und nimmt das
## Zeichen mit. Coroutine wie _run_spawn_batch, `gen` bindet sie an ihre Welle.
func _spawn_mini_boss(gen: int) -> float:
	if _mini_boss.has("duel"):
		await _announce_duel(gen)
		return 0.0
	var cloze := _mini_boss.has("golem")
	var plan: Dictionary = _mini_boss.get("golem" if cloze else "boss", {})
	_mini_boss.erase("golem" if cloze else "boss")
	if plan.is_empty():
		_total = maxi(0, _total - ((_mini_boss.get("gaps", []) as Array).size() if cloze else 1))
		EventBus.wave_totals.emit(_total)
		_check_end()
		return 0.0
	var at := Vector3(0.0, 0.0, SPAWN_Z)
	var aura := BossAura.new()
	aura.position = at
	add_child(aura)
	_mini_boss_banner.play(MiniBoss.ANNOUNCE_LEAD)
	Sfx.play(&"spell_thunder_windup")
	_shake(0.4)
	await get_tree().create_timer(MiniBoss.ANNOUNCE_LEAD, false, true).timeout
	if _finished or not is_inside_tree() or gen != _wave_gen:
		aura.queue_free()
		return 0.0
	if cloze:
		_golem = _spawn_golem(plan, at)
		_cloze_panel.prepare(_mini_boss.get("cloze", {}))
		aura.reparent(_golem, false)
		aura.position = Vector3.ZERO
		_spawn_explosion(at + Vector3(0.0, 1.5, 0.0), BossAura.GLOW, 2.2, false)
		_shake(0.7)
		return 0.0
	var monster := _spawn_plan(plan, at, MiniBoss.PACE)
	aura.reparent(monster, false)
	aura.position = Vector3.ZERO
	_spawn_explosion(at + Vector3(0.0, 1.5, 0.0), BossAura.GLOW, 2.2, false)
	_shake(0.7)
	_typing_monster = monster if float(plan.get("gap", 0.0)) > 0.0 else null
	return 0.0


## Wie beim Formen-Boss angekündigt, dann übernimmt das Duell das Bild.
func _announce_duel(gen: int) -> void:
	var aura := BossAura.new()
	aura.position = Vector3(0.0, 0.0, SPAWN_Z)
	add_child(aura)
	_mini_boss_banner.play(MiniBoss.ANNOUNCE_LEAD)
	Sfx.play(&"spell_thunder_windup")
	_shake(0.4)
	await get_tree().create_timer(MiniBoss.ANNOUNCE_LEAD, false, true).timeout
	aura.queue_free()
	if _finished or not is_inside_tree() or gen != _wave_gen:
		return
	_open_duel()


## Das Duell beginnt (ADR 0042): die Kopfleiste bleibt, Eingabe, Zauber und Ansicht ruhen.
## Im Zeitraffer gibt es kein Duell; er zählt dann als erledigt, ohne Antworten.
func _open_duel() -> void:
	if _finished:
		return
	if _fast_resolving:
		_end_duel()
		return
	if _duel == null:
		_duel = DuelStage.new()
		_duel.ground = _scenery.ground_y
		_duel.goal_z = GOAL_Z
		_duel.slow = _slow_motion
		add_child(_duel)
		_duel.answered.connect(_on_duel_answered)
		_duel.finished.connect(_end_duel)
	_duel_on = true
	_duel_asked = {}
	_duel_last = {}
	_duel_rounds = 0
	_duel_hurt = false
	_set_controls(false)
	_spell_slots.visible = false
	_legend.visible = false
	_fast_resolve_button.visible = false
	_view_button.visible = false
	_duel.run(_duel_question, _duel_judge, int(_mini_boss.get("hp", DuelStage.HP)))
	_duel.set_locked(not _input_enabled)


## Die Frage der Phase (DuelStage.PICK/TYPE), geplant jetzt (WaveGenerator.plan); {} ohne.
func _duel_question(phase: String) -> Dictionary:
	var listing: Array = _mini_boss.get("listing", [])
	var indices: Array = _mini_boss.get("pick" if phase == DuelStage.PICK else "type", [])
	for attempt in indices.size():
		var i := DuelBoss.next_task(indices, _duel_asked, int(_duel_last.get(phase, -1)))
		if i < 0:
			return {}
		_duel_asked[i] = int(_duel_asked.get(i, 0)) + 1
		_duel_last[phase] = i
		var plan := _generator.plan(listing[i])
		if plan.is_empty():
			continue
		var task: Dictionary = plan["task"]
		var accepted: Array = task.get("accepted_answers", [])
		if accepted.is_empty():
			continue
		var q := {"plan": plan, "prompt": str(task.get("prompt", "")),
				"type": str(task.get("lexeme_type", "")), "accepted": accepted}
		if phase == DuelStage.TYPE:
			q["seconds"] = DuelBoss.window(DuelBoss.BASE_TYPE, float(plan["speed"]))
		else:
			var cards := DuelBoss.options(str(accepted[0]), accepted, _duel_near(listing[i]),
					_duel_far(listing, i), _evaluator, _rng)
			if cards.is_empty():
				continue
			q["options"] = cards["options"]
			q["answer"] = cards["answer"]
			q["seconds"] = DuelBoss.window(DuelBoss.BASE_PICK, float(plan["speed"]))
		_duel_rounds += 1
		return q
	return {}


## Falsche Karten aus demselben Wort: seine übrigen Formen und die Grundform.
static func _duel_near(candidate: Dictionary) -> Array:
	if not DuelBoss.is_form(candidate):
		return []
	var source: Dictionary = candidate["source"]
	var near: Array = [Lexeme.foreign(source)]
	for form in ContentRegistry.forms_for(str(source.get("id", ""))):
		near.append(str(form.get("value", "")))
	return near


## Falsche Karten aus anderen Wörtern der Auflistung: dieselbe Form, bei einer Übersetzung
## die Grundform eines Worts derselben Wortart.
static func _duel_far(listing: Array, index: int) -> Array:
	var candidate: Dictionary = listing[index]
	var own := str(candidate["source"].get("id", ""))
	var form_type := str((candidate.get("extra", {}) as Dictionary).get("form_type", ""))
	var word_type := str(candidate["source"].get("type", ""))
	var far: Array = []
	var seen := {own: true}
	for c in listing:
		var source: Dictionary = c["source"]
		var id := str(source.get("id", ""))
		if seen.has(id):
			continue
		seen[id] = true
		if form_type.is_empty():
			if str(source.get("type", "")) == word_type:
				far.append(Lexeme.foreign(source))
			continue
		for form in ContentRegistry.forms_for(id, form_type):
			far.append(str(form.get("value", "")))
	return far


func _duel_judge(q: Dictionary, typed: String) -> bool:
	return bool(_evaluator.evaluate(q.get("accepted", []), typed, true)["matched"])


## Bucht eine Antwort sofort (ADR 0042, Punkt 5): richtig wie ein besiegtes Monster, eine
## verpatzte Abwehr wie ein durchgebrochenes, ein falscher Angriff kostet nichts.
func _on_duel_answered(q: Dictionary, phase: String, correct: bool, chosen: int, typed: String,
		ms: int) -> void:
	if not _duel_on or _finished:
		return
	var plan: Dictionary = q.get("plan", {})
	var task: Dictionary = plan.get("task", {})
	var task_id := str(task.get("learnable_id", ""))
	var picked := phase == DuelStage.PICK
	_wave_shown[str(task.get("source_id", ""))] = _spawned
	var newly := PlayerProgress.record(task_id, correct, ms,
			float(task.get("initial_confidence", -1.0)), -1,
			DuelBoss.PICK_GAIN if picked else 1.0)
	EventBus.item_reviewed.emit(task_id, correct, ms)
	EventBus.duel_answered.emit(task_id, phase, correct, chosen, typed, ms)
	var snapshot := _snapshot_of(task, not correct)
	_wave_played_tasks.append(snapshot)
	if correct:
		_wave_correct += 1
		PlayerLevel.gain(int(plan["xp"]))
		_wave_xp += int(plan["xp"])
		var info := (plan["monster_def"] as Dictionary).duplicate()
		info["reward"] = plan["reward"]
		EventBus.monster_defeated.emit(info, true)
		if newly:
			EventBus.task_mastered.emit(task_id)
			var lexeme_id := PlayerProgress.mastered_lexeme_of(task_id)
			if not lexeme_id.is_empty():
				EventBus.lexeme_mastered.emit(lexeme_id)
			_check_level_mastered()
		return
	if not picked:
		return
	_duel_hurt = true
	_wave_leaked += 1
	_wave_leaked_tasks.append(snapshot)
	EventBus.fortress_damaged.emit(int(plan["damage"]))
	if int(plan["damage"]) > 0:
		_wave_damaged = true
	_wave_low_hp = mini(_wave_low_hp, GameState.fortress_health)
	if GameState.fortress_health <= 0:
		_stop_duel()
		_finish_wave(false)


## Der Champion ist gefallen (oder das Duell fiel im Zeitraffer aus): er zählt als ein
## erschienenes Monster, die Welle geht zu Ende.
func _end_duel() -> void:
	if _duel_on:
		EventBus.duel_ended.emit(_duel_rounds)
		if _duel.hp <= 0:
			EventBus.mini_boss_won.emit(DuelBoss.KIND, not _duel_hurt)
	_release_duel()
	_mini_boss = {}
	_spawned += 1
	_check_end()


## Bricht ein laufendes Duell ab (Rasten, Wellenende); gebucht bleibt, was gebucht ist.
func _stop_duel() -> void:
	if not _duel_on:
		return
	_duel.stop()
	_release_duel()


func _release_duel() -> void:
	_duel_on = false
	_legend.visible = true
	if _finished:
		return
	_spell_slots.visible = true
	_fast_resolve_button.visible = true
	_view_button.visible = _view_selectable
	_set_controls(_input_enabled)


## Der Boss ist getroffen: an seiner Stelle stehen seine Formen (MiniBoss.split_positions).
func _split_mini_boss(at: Vector3) -> void:
	var splits: Array = _mini_boss.get("splits", [])
	_mini_boss.erase("splits")
	if splits.is_empty():
		return
	_total += splits.size()
	_splits_left = splits.size()
	_split_leaked = false
	EventBus.wave_totals.emit(_total)
	var spots := MiniBoss.split_positions(at, splits.size(), GOAL_Z, LANE_HALF_WIDTH)
	for k in splits.size():
		var monster := _spawn_plan(splits[k], spots[k])
		monster.flinch(at)


## Stellt den Golem des Lückentexts bei `at` aufs Feld. Er zählt nicht und ist kein Ziel:
## nicht in `_active`, ohne Spawn-Zeile; seine Lücken zählen erst mit der Abgabe.
func _spawn_golem(plan: Dictionary, at: Vector3) -> Monster:
	var golem := _golem_spare if _golem_spare != null and is_instance_valid(_golem_spare) \
			else _build_golem(plan)
	_golem_spare = null
	golem.screen_sized_label = _fp != null
	golem.position = at
	golem.process_mode = Node.PROCESS_MODE_INHERIT
	golem.visible = true
	golem.add_to_group(Monster.PLATE_GROUP)
	golem.run()
	_golem_standing = false
	return golem


## Baut den Golem des geplanten Lückentexts schon zum Wellenbeginn, still und ohne Schild unter
## dem Boden, wo die Kamera ihn einmal zeichnet (FxWarmup.hidden_point): sein großes Modell
## aufzubauen und erstmals zu zeichnen ließe sonst das Bild beim Auftritt stocken.
func _prebuild_golem() -> void:
	if _golem_spare != null and is_instance_valid(_golem_spare):
		_golem_spare.queue_free()
	_golem_spare = null
	var plan: Dictionary = _mini_boss.get("golem", {})
	if plan.is_empty():
		return
	_golem_spare = _build_golem(plan)
	_golem_spare.process_mode = Node.PROCESS_MODE_DISABLED
	_golem_spare.remove_from_group(Monster.PLATE_GROUP)
	var hidden := FxWarmup.hidden_point(get_viewport().get_camera_3d())
	if hidden.is_finite():
		_golem_spare.position = hidden
	else:
		_golem_spare.visible = false


func _build_golem(plan: Dictionary) -> Monster:
	var golem := MONSTER_SCENE.instantiate() as Monster
	golem.setup(plan["monster_def"], plan["task"], GOAL_Z, ClozeBoss.RUN_SPEED * Monster.UNITS_PER_M)
	golem.position = Vector3(0.0, 0.0, SPAWN_Z)
	_monsters.add_child(golem)
	return golem


## Der Golem ist angekommen: er bleibt mit einem Stampfen stehen, kurz danach kommt die Tafel.
func _golem_stops() -> void:
	_golem_standing = true
	var golem := _golem
	golem.stand()
	_shake(0.25)
	await get_tree().create_timer(ClozeBoss.STAND_BEFORE_PANEL, false, true).timeout
	if golem != _golem or not is_instance_valid(golem) or _cloze_since_ms >= 0:
		return
	_open_cloze()


## Der Golem steht: die Zeit hält an (Baum-Pause wie das Standbild) und die Tafel geht auf.
## Im Zeitraffer gibt es keine Tafel, die Lücken zählen leer.
func _open_cloze() -> void:
	if _finished:
		return
	if _fast_resolving:
		_book_cloze([])
		return
	_golem.stand()
	_cloze_since_ms = Time.get_ticks_msec()
	get_tree().paused = true
	_set_controls(false)
	_cloze_panel.open(_mini_boss.get("cloze", {}))
	_cloze_panel.set_locked(not _input_enabled)


func _on_cloze_submitted(typed: Array) -> void:
	var cloze: Dictionary = _mini_boss.get("cloze", {})
	var plans: Array = _mini_boss.get("gaps", [])
	_cloze_rows = ClozeBoss.judge(_evaluator, cloze.get("gaps", []), typed)
	_cloze_panel.show_result(_cloze_rows)
	var gaps: Array = []
	for i in mini(_cloze_rows.size(), plans.size()):
		gaps.append({"id": str(plans[i]["task"].get("learnable_id", "")),
				"hit": _cloze_rows[i]["hit"], "exact": _cloze_rows[i]["exact"]})
	EventBus.cloze_submitted.emit(str(cloze.get("id", "")), gaps, typed,
			Time.get_ticks_msec() - _cloze_since_ms)


## Die Auflösung ist gelesen: die Zeit läuft weiter, die Wartezeit der Monster verschiebt sich
## um die Dauer der Tafel, und die Lücken werden gebucht.
func _on_cloze_closed() -> void:
	if _cloze_since_ms < 0:
		return
	var held := Time.get_ticks_msec() - _cloze_since_ms
	_cloze_since_ms = -1
	for monster in _active:
		monster.spawned_at_ms += held
	get_tree().paused = false
	_book_cloze(_cloze_rows)


## Bricht die Tafel ohne Buchung ab (Rasten, Wellenende); ihre Lücken bleiben offen.
func _close_cloze() -> void:
	if _cloze_since_ms < 0:
		return
	_cloze_since_ms = -1
	_cloze_rows = []
	_cloze_panel.dismiss()
	get_tree().paused = false


## Bucht die Lücken wie Monster: eine richtige wie ein besiegtes (Punkte, Erfahrung), eine
## falsche oder leere wie ein durchgelassenes, mit dem Schaden ihrer Aufgabe. Beide gehen in
## den Lernstand, ohne Antwortzeit. `rows` aus ClozeBoss.judge, leer heißt alles falsch.
func _book_cloze(rows: Array) -> void:
	var cloze: Dictionary = _mini_boss.get("cloze", {})
	var plans: Array = _mini_boss.get("gaps", [])
	var judged := not rows.is_empty()
	if rows.is_empty():
		rows = ClozeBoss.judge(_evaluator, cloze.get("gaps", []), [])
	_cloze_history.note_shown(str(cloze.get("id", "")))
	_mini_boss = {}
	_cloze_rows = []
	if _golem != null and is_instance_valid(_golem):
		_spawn_explosion(_golem.position + Vector3(0.0, 2.0, 0.0), BossAura.GLOW, 3.0)
		Sfx.play(&"monster_kill")
		_golem.queue_free()
	_golem = null
	_golem_standing = false
	var missed := 0
	var mastered := false
	for i in mini(rows.size(), plans.size()):
		var plan: Dictionary = plans[i]
		var task: Dictionary = plan["task"]
		var hit := bool(rows[i]["hit"])
		var task_id := str(task.get("learnable_id", ""))
		_wave_shown[str(task.get("source_id", ""))] = _spawned
		_spawned += 1
		var newly := PlayerProgress.record(task_id, hit, 0,
				float(task.get("initial_confidence", -1.0)))
		EventBus.item_reviewed.emit(task_id, hit, 0)
		var snapshot := _snapshot_of(task, not hit)
		_wave_played_tasks.append(snapshot)
		if hit:
			_wave_correct += 1
			PlayerLevel.gain(int(plan["xp"]))
			_wave_xp += int(plan["xp"])
			var info := (plan["monster_def"] as Dictionary).duplicate()
			info["reward"] = plan["reward"]
			EventBus.monster_defeated.emit(info, true)
			if newly:
				mastered = true
				EventBus.task_mastered.emit(task_id)
				var lexeme_id := PlayerProgress.mastered_lexeme_of(task_id)
				if not lexeme_id.is_empty():
					EventBus.lexeme_mastered.emit(lexeme_id)
			continue
		missed += 1
		_wave_leaked += 1
		_wave_leaked_tasks.append(snapshot)
		EventBus.fortress_damaged.emit(int(plan["damage"]))
		if int(plan["damage"]) > 0:
			_wave_damaged = true
		_wave_low_hp = mini(_wave_low_hp, GameState.fortress_health)
	if missed > 0:
		_spawn_explosion(Vector3(0.0, 1.0, GOAL_Z), Color(1.0, 0.45, 0.12), 2.6)
		_shake(0.9)
		Sfx.play(&"fortress_hit")
	if GameState.fortress_health <= 0:
		_finish_wave(false)
		return
	if judged:
		EventBus.mini_boss_won.emit(ClozeBoss.KIND_CLOZE, missed == 0)
	if mastered:
		_check_level_mastered()
	_set_controls(_input_enabled and not _finished)
	_check_end()


## Stellt das Monster zu `plan` bei `at` aufs Feld und zählt es. `pace`: Anteil des Tempos.
func _spawn_plan(plan: Dictionary, at: Vector3, pace := 1.0) -> Monster:
	var monster := MONSTER_SCENE.instantiate() as Monster
	# Der Zeitwandler-Skill bremst erst hier, hinter der Formel: `plan["reward"]` und
	# `plan["xp"]` bleiben, was `t - c` sagt.
	monster.setup(plan["monster_def"], plan["task"], GOAL_Z, plan["speed"] * _monster_pace * pace)
	monster.mastered = bool(plan.get("mastered", false))
	monster.damage = plan["damage"]
	monster.reward = plan["reward"]
	monster.xp = plan["xp"]
	monster.spawned_at_ms = Time.get_ticks_msec()
	monster.screen_sized_label = _fp != null
	monster.position = at
	monster.reached_goal.connect(_on_monster_reached_goal)
	_monsters.add_child(monster)
	_active.append(monster)
	_spell_fx.on_spawn(monster, _spells.on_spawn(monster))
	_wave_shown[str(plan["task"].get("source_id", ""))] = _spawned
	_intro.note_spawn(plan["task"])
	_spawned += 1
	if str(plan["task"].get("task_type", "")) == Endings.TASK_TYPE:
		_wave_endings += 1
	EventBus.monster_spawned.emit(plan["monster_def"], plan["task"])
	var mastered := PlayerProgress.is_mastered(str(plan["task"].get("learnable_id", "")))
	if not mastered:
		_wave_open += 1
	# Den Boss holt kein Katapult: erst die Antwort sprengt ihn.
	if _catapult and _fortress_tier >= FortressModel.CATAPULT_TIER and mastered \
			and str(plan["task"].get("mini_boss", "")) != Monster.MINI_BOSS:
		_catapult_later(monster, _wave_gen)
	return monster


## Muss der nächste Spawn offen sein? Eine Testliste behält ihre Reihenfolge.
func _open_due() -> bool:
	return _playlist_order.is_empty() \
			and WaveGenerator.open_due(_wave_open, _spawned - _open_from)


## Darf der nächste Spawn eine Endung tragen? Eine Testliste bestimmt den Anteil selbst.
func _endings_allowed() -> bool:
	return not _playlist_order.is_empty() \
			or WaveGenerator.endings_allowed(_wave_endings, _spawned - _open_from)


func _on_answer_submitted(text: String) -> void:
	if _finished:
		return
	# In der Feier steht das Spiel: die Antwort aufheben, nicht in der Pause auswerten.
	if _celebration.is_playing() or _spelling.is_busy():
		_held_answers.append(text)
		return
	var targets := _hittable()
	var answers: Array = []
	for monster in targets:
		answers.append(monster.task.get("accepted_answers", []))
	var hit := best_hit(_evaluator, answers, text)
	if int(hit["index"]) >= 0:
		_score_hit(targets[int(hit["index"])], text, hit["verdict"])
		return
	# Falscheingabe: kein Lernstand-Eintrag, sie gehört zu keiner Aufgabe (gescheitert wird
	# an der Festung). Die Spur bekommt sie mit den Aufgaben auf dem Feld.
	EventBus.answer_judged.emit(text, {
		"matched": false, "complete": false, "learnable_id": "", "source_id": "",
		"response_time_ms": 0, "canonical": "", "candidates": _active_learnable_ids(),
		"unseen": _unseen_learnable_ids(),
	})
	if _fp != null and _fp.weapon == FirstPersonView.Weapon.BOW:
		_miss_with_arrow()
	else:
		_wrong_feedback()


## Welches Monster eine Antwort trifft: `answers` hält je Monster seine accepted_answers.
## Rückgabe {index, verdict}, index -1 ohne Treffer. Rang: vollständig vor unvollständig,
## darin exakt vor nachsichtig (ADR 0008), bei Gleichstand das erste.
static func best_hit(evaluator: AnswerEvaluator, answers: Array, text: String) -> Dictionary:
	var best := {"index": -1, "verdict": {}}
	var best_rank := -1
	for i in answers.size():
		var verdict := evaluator.evaluate(answers[i], text, true)
		if not bool(verdict["matched"]):
			continue
		var rank := 2 * int(bool(verdict["complete"])) + int(bool(verdict["exact"]))
		if rank > best_rank:
			best = {"index": i, "verdict": verdict}
			best_rank = rank
		if rank == 3:
			break
	return best


## Die learnable_ids der Aufgaben auf dem Feld, nur für die Spur.
func _active_learnable_ids() -> Array:
	var ids: Array = []
	for monster in _active:
		ids.append(str(monster.task.get("learnable_id", "")))
	return ids


## Die Monster, die eine Antwort treffen kann: alle, in der Ich-Sicht nur die im Bild.
func _hittable() -> Array[Monster]:
	if _fp == null:
		return _active
	var out: Array[Monster] = []
	for monster in _active:
		if _in_view(monster):
			out.append(monster)
	return out


func _in_view(monster: Monster) -> bool:
	return monster.in_view(_fp.camera)


## Für die Spur: die Aufgaben auf dem Feld, aber außerhalb des Bildes. Leer ohne Ich-Sicht.
func _unseen_learnable_ids() -> Array:
	var ids: Array = []
	if _fp == null:
		return ids
	for monster in _active:
		if not _in_view(monster):
			ids.append(str(monster.task.get("learnable_id", "")))
	return ids


## Baut die Ich-Sicht auf (ARCHITECTURE „Ich-Sicht (Späher-Baum)“). Die Iso-Kamera
## bleibt in der Szene, Boden und Deko sind für ihren Blick gebaut.
func _setup_first_person() -> void:
	_fp = FIRST_PERSON_SCENE.instantiate() as FirstPersonView
	_fp.speed = FirstPersonView.speed_for(_skill_bonuses)
	_fp.weapons = FirstPersonView.weapons_for(_skill_bonuses)
	_fp.explosive = FirstPersonView.explodes_for(_skill_bonuses)
	_fp.bounds = Rect2(-BattleScenery.FIELD_HALF_X + 1.0, SPAWN_Z - 1.0,
			2.0 * (BattleScenery.FIELD_HALF_X - 1.0), GOAL_Z - 1.5 - (SPAWN_Z - 1.0))
	_fp.position = Vector3(0.0, 0.0, GOAL_Z - 2.0)
	_fp.answer_input = _answer_input
	add_child(_fp)
	(_fp.get_node("Overlay/Markers") as OffscreenMarkers).track(_fp.camera,
			func() -> Array[Monster]: return _active)
	# Kopie: geladene Ressourcen sind geteilt, der Nebel käme sonst in die nächste Iso-Sicht.
	var world := $WorldEnvironment as WorldEnvironment
	_iso_env = world.environment
	var env := _iso_env.duplicate() as Environment
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_DEPTH
	env.fog_light_color = env.background_color
	env.fog_depth_begin = FirstPersonView.FOG_BEGIN
	env.fog_depth_end = FirstPersonView.FOG_END
	world.environment = env
	_answer_input.first_person = true
	_answer_input.weapon_switch = _fp.weapons.size() > 1
	_scenery.scale_grass(BattleScenery.GRASS_SCALE_FIRST_PERSON)


## Zurück auf die Iso-Kamera; die Maus gibt die Ich-Sicht beim Verlassen selbst frei.
func _teardown_first_person() -> void:
	_camera.make_current()
	_fp.set_active(false)
	_fp.queue_free()
	_fp = null
	($WorldEnvironment as WorldEnvironment).environment = _iso_env
	GraphicsQuality.apply_environment($WorldEnvironment as WorldEnvironment)
	_answer_input.first_person = false
	_answer_input.weapon_switch = false
	_scenery.scale_grass(1.0 / BattleScenery.GRASS_SCALE_FIRST_PERSON)


## Wechselt zwischen Iso- und Ich-Sicht; false, wenn gerade nicht gewechselt werden darf.
## Nicht, solange ein Pfeil, Anlauf oder Stein unterwegs ist: der hängt an seiner Sicht.
## Der Wechsel gilt auch für den nächsten Kampf (RunRequest).
func _toggle_view() -> bool:
	if not _view_selectable or _finished or _warming or _fast_resolving or not _input_enabled \
			or _cutscene or _underway > 0 or get_tree().paused \
			or _fast_resolve_confirm.visible or _answer_input.is_typing():
		_view_button.set_pressed_no_signal(_fp != null)
		return false
	if _fp == null:
		_setup_first_person()
		_fp.set_active(true)
		_warm_first_person()
	else:
		_teardown_first_person()
	_shake_left = 0.0
	_camera.position = _cam_base
	var large := _fp != null
	for monster in _active:
		monster.screen_sized_label = large
	_word_plates.restyle()
	_view_button.set_pressed_no_signal(large)
	RunRequest.want_first_person(large)
	return true


## Ob `event` die Sicht wechselt: V ohne Strg und Alt, nur bei geschlossener Eingabe.
static func view_key(event: InputEvent) -> bool:
	var key := event as InputEventKey
	return key != null and key.pressed and not key.echo and key.keycode == KEY_V \
			and not key.ctrl_pressed and not key.alt_pressed and not key.meta_pressed


## Treffer verbuchen. `verdict` ist das Urteil des AnswerEvaluator, leer für einen Treffer
## ohne Abzug. Ein nachsichtiges Urteil kostet nichts, zeigt aber nach dem Zerplatzen die
## richtige Form im Standbild (SpellingFreeze, ADR 0010), erst danach eine Meister-Feier.
func _score_hit(monster: Monster, text: String = "", verdict: Dictionary = {}) -> void:
	var complete := bool(verdict.get("complete", true))
	var exact := bool(verdict.get("exact", true))
	var full_form := "" if complete and exact else str(verdict.get("canonical", ""))
	var book := TaskResolver.book_form(monster.task, str(verdict.get("canonical", "")))
	if not book.is_empty():
		full_form = book
	var rt := Time.get_ticks_msec() - monster.spawned_at_ms
	var task_id := str(monster.task.get("learnable_id", ""))
	if not full_form.is_empty():
		# Vor record(): eine Meisterung durch diese Antwort feiert erst nach dem Standbild.
		_celebration.hold()
		_spelling_due[monster.get_instance_id()] = [full_form,
				AnswerEvaluator.spelling_marks(full_form, text),
				AnswerEvaluator.missing_marks(full_form, text)]
	_last_left = monster.seconds_left() if _spawned >= _total and _active.size() == 1 else INF
	if bool(monster.task.get("help", false)):
		_score_copy(monster, text, complete, exact, full_form, rt)
		return
	# Der Stand davor: record() überschreibt, woran Revanche und Co. hängen.
	var badge_ctx := _badges.before_hit(task_id)
	var newly_mastered := PlayerProgress.record(task_id, true, rt,
			float(monster.task.get("initial_confidence", -1.0)))
	EventBus.item_reviewed.emit(task_id, true, rt)
	# Nach record(): Mithörer lesen die neue Confidence, die alte steht in der Spawn-Zeile.
	EventBus.answer_judged.emit(text, {
		"matched": true, "complete": complete, "exact": exact, "learnable_id": task_id,
		"source_id": str(monster.task.get("source_id", "")), "response_time_ms": rt,
		"canonical": full_form, "candidates": _active_learnable_ids(),
		"hint": monster.initial_shown,
	})
	# Nach answer_judged, damit die Spur erst die Antwort und dann die Meisterung zeigt.
	if newly_mastered:
		EventBus.task_mastered.emit(task_id)
		var lexeme_id := PlayerProgress.mastered_lexeme_of(task_id)
		if not lexeme_id.is_empty():
			EventBus.lexeme_mastered.emit(lexeme_id)
	# Nach der Meisterung: ihre Feier geht vor.
	_announce_badges(_badges.after_hit(badge_ctx))
	if newly_mastered:
		_check_level_mastered()
	if _badges.revenges_this_wave >= Achievements.REVENGES:
		AchievementBook.unlock("revenge_3")
	_finish_hit(monster)


## Die Lösung stand auf dem Schild (ADR 0027): Abtippen ist kein Abruf und kommt nicht in
## den Lernstand, keine Plakette. Die Aufgabe kommt bald ohne Lösung wieder.
func _score_copy(monster: Monster, text: String, complete: bool, exact: bool, full_form: String,
		rt: int) -> void:
	var task_id := str(monster.task.get("learnable_id", ""))
	_intro.note_copied(monster.task)
	EventBus.answer_judged.emit(text, {
		"matched": true, "complete": complete, "exact": exact, "learnable_id": task_id,
		"source_id": str(monster.task.get("source_id", "")), "response_time_ms": rt,
		"canonical": full_form, "candidates": _active_learnable_ids(), "help": true,
	})
	_finish_hit(monster)


## Das Bild eines Treffers, je nach Waffe.
func _finish_hit(monster: Monster) -> void:
	var weapon := _fp.weapon if _fp != null else FirstPersonView.Weapon.NONE
	if weapon == FirstPersonView.Weapon.CHARGE:
		_defeat_by_charge(monster)
	elif weapon == FirstPersonView.Weapon.BOW:
		_defeat_by_arrow(monster)
	else:
		_defeat(monster)
	_flash_feedback(FLASH_CORRECT)


## Eine Meister-Feier pausiert den Baum; nur process_mode ALWAYS läuft weiter (Feier,
## Eingabe, Sfx). Die Feier zählt nicht als Bedenkzeit der Monster (Antwortzeit ist
## Echtzeit). Bei mehreren Feiern kommt `started` je Feier, `finished` nach der letzten.
func _on_celebration_started(duration_ms: int) -> void:
	get_tree().paused = true
	for monster in _active:
		monster.spawned_at_ms += duration_ms


func _on_celebration_finished() -> void:
	get_tree().paused = false
	var held := _held_answers.duplicate()
	_held_answers.clear()
	for text in held:
		_on_answer_submitted(text)
	_check_end()


## Das Standbild, falls _score_hit eines vorgemerkt hat. `key` und `at` stammen von vor dem
## Zerplatzen.
func _spell_out(key: int, at: Vector3) -> void:
	if not _spelling_due.has(key):
		return
	var due: Array = _spelling_due[key]
	_spelling_due.erase(key)
	var target := at + Vector3(0.0, 1.0, 0.0)
	_spelling.play(str(due[0]), due[1],
			spelling_zoom(_fp.camera if _fp != null else _camera, target), due[2])


## Die Kamerafahrt des Standbilds: k = 0 Spielbild, k = 1 ganz herangefahren. Den
## Ausgangsstand nimmt sie beim ersten Aufruf, k = 0 stellt ihn genau wieder her. `turn`:
## Anteil der Drehung zum Ziel in der Ich-Sicht. Statisch für die Werkbank (`--spelling`).
static func spelling_zoom(camera: Camera3D, target: Vector3, turn := SPELLING_TURN) -> Callable:
	var start := {}
	if camera.projection != Camera3D.PROJECTION_ORTHOGONAL:
		return func(k: float) -> void:
			if start.is_empty():
				start["fov"] = camera.fov
				start["from"] = camera.global_basis.get_rotation_quaternion()
				var look := Basis.looking_at(target - camera.global_position, Vector3.UP)
				start["to"] = (start["from"] as Quaternion).slerp(
						look.get_rotation_quaternion(), turn)
			camera.fov = lerpf(start["fov"], float(start["fov"]) * SPELLING_FOV, k)
			camera.global_basis = Basis((start["from"] as Quaternion).slerp(start["to"], k))
	return func(k: float) -> void:
		if start.is_empty():
			start["size"] = camera.size
			start["pos"] = camera.global_position
			# Wohin die Bildmitte auf der Höhe des Ziels zeigt: von dort zum Ziel wird geschwenkt.
			var forward := -camera.global_basis.z
			var t := (target.y - camera.global_position.y) / forward.y if absf(forward.y) > 0.001 else 0.0
			start["pan"] = (target - (camera.global_position + forward * t)) * SPELLING_ISO_PAN
		camera.size = lerpf(start["size"], float(start["size"]) * SPELLING_ISO_SIZE, k)
		camera.global_position = (start["pos"] as Vector3) + (start["pan"] as Vector3) * k


## Das Standbild hält den Kampf an wie eine Feier, außer die Festung fiel in seinem Vorlauf.
func _on_spelling_started(duration_ms: int) -> void:
	if _finished:
		return
	_on_celebration_started(duration_ms)


## Das Standbild ist vorbei: weiter mit dem Kampf oder der anstehenden Feier derselben Antwort.
func _on_spelling_finished() -> void:
	get_tree().paused = false
	# Fliegt noch ein Pfeil zu einem Monster mit Standbild, wartet dessen Feier mit.
	if _spelling_due.is_empty():
		_celebration.release()
	if _celebration.is_playing() or _finished:
		return
	var held := _held_answers.duplicate()
	_held_answers.clear()
	for text in held:
		_on_answer_submitted(text)
	_check_end()


## Debug-Panel: der Mini-Boss der Art `kind` sofort, auf leerem Feld wie in seiner Welle.
## Geplant aus dem Bereich des Laufs und gebucht wie im Spiel; die geräumten Monster zählen
## nicht.
func _on_debug_mini_boss(kind: String) -> void:
	if _finished or not _input_enabled or _cloze_since_ms >= 0 or _duel_on:
		return
	var spawns := _generate_wave(_difficulty, _wave_number)
	var plan := _plan_mini_boss(spawns[-1].get("task_pool", {}), kind) \
			if not spawns.is_empty() else {}
	if plan.is_empty():
		push_warning("WaveForm: kein Mini-Boss der Art %s im Bereich des Laufs" % kind)
		return
	_wave_gen += 1
	_clear_active_monsters()
	_mini_boss = plan
	_total = (plan["gaps"] as Array).size() if plan.has("gaps") else 1
	_spawned = 0
	EventBus.wave_totals.emit(_total)
	_prebuild_golem()
	if not _warmed.has(WARMED_AURA):
		_warm_later_aura()
	if plan.has("duel") and not _warmed.has(WARMED_DUEL):
		_warmed[WARMED_DUEL] = true
		FxWarmup.run_hidden(_world, get_viewport().get_camera_3d(), DuelStage.specimens())
	_spawn_mini_boss(_wave_gen)


## Debug-Panel: feiert mit dem Wort des ersten Monsters, an Lernstand und Spur vorbei.
## Nicht in der Pause: die Feier gäbe am Ende den Baum frei.
func _on_debug_celebration(word: bool) -> void:
	if not _input_enabled:
		return
	var task: Dictionary = _active[0].task if not _active.is_empty() else {}
	if word:
		_celebration.celebrate(MasteryCelebration.Kind.WORD, str(task.get("source_id", "")))
	else:
		_celebration.celebrate(MasteryCelebration.Kind.TASK, str(task.get("learnable_id", "")))


## Meldet Plaketten der Spur und der Feier; true, wenn welche da waren.
func _announce_badges(badges: Array) -> bool:
	for badge: Dictionary in badges:
		EventBus.badge_earned.emit(str(badge["id"]), int(badge["tier"]))
		_celebration.announce(badge)
	return not badges.is_empty()


## „Meistern“: ist jetzt nichts mehr offen, feiert eine Plakette das Level. Keine Plakette
## im Sinn von Badges, also ohne `badge_earned`.
func _check_level_mastered() -> void:
	if _level_mastered or not RunRequest.mastering() \
			or not RunRequest.missing_ids(Array(RunRequest.level().get("scope", []))).is_empty():
		return
	_level_mastered = true
	_celebration.announce({"id": "level_mastered", "tier": 0, "mark": "",
			"title": "Level gemeistert!", "detail": "Alles sitzt. Gleich geht es mit allem weiter.",
			"palette": &"gold", "sound": Badges.sound_of(&"gold")})


## Debug-Panel: zeigt reihum je eine Plakette jeder Art, ohne Spur und Datei.
func _on_debug_badge() -> void:
	if not _input_enabled:
		return
	var samples := Badges.samples()
	_celebration.announce(samples[_debug_badge % samples.size()])
	_debug_badge += 1


func _shake(magnitude: float = SHAKE_MAGNITUDE) -> void:
	if _cutscene:
		return
	_shake_left = SHAKE_DURATION
	_shake_mag = magnitude


func _flash_feedback(color: Color) -> void:
	_flash.color = Color(color.r, color.g, color.b, 0.35)
	_flash.modulate = Color(1, 1, 1, 1)
	create_tween().tween_property(_flash, "modulate:a", 0.0, 0.4)


## Momentaufnahme der Aufgabe eines Monsters für die Auflösung nach der Welle.
## `leaked`: durchgelassen; source_id/learnable_id zum Flaggen im Reveal.
func _task_snapshot(monster: Monster, leaked: bool) -> Dictionary:
	return _snapshot_of(monster.task, leaked)


static func _snapshot_of(task: Dictionary, leaked: bool) -> Dictionary:
	return {
		"prompt": String(task.get("prompt", "")),
		"prompt_alt": (task.get("prompt_alt", []) as Array).duplicate(),
		"answers": (task.get("accepted_answers", []) as Array).duplicate(),
		"lexeme_type": String(task.get("lexeme_type", "")),
		"task_type": String(task.get("task_type", "")),
		"meaning": String(task.get("meaning", "")),
		# Gemeldet wird das Wort, bei einer Endung ihr Trägerwort.
		"source_id": String(task.get("carrier_id", task.get("source_id", ""))),
		"learnable_id": String(task.get("learnable_id", "")),
		"leaked": leaked,
	}


func _defeat(monster: Monster) -> void:
	_book_defeat(monster)
	var key := monster.get_instance_id()
	var at := monster.global_position
	_burst(monster)
	_spell_out(key, at)
	_check_end()


## Sturmangriff (Späher-Baum): gebucht wird sofort, nur das Bild wartet auf den Aufprall.
## Das Monster bleibt stehen und ist aus _active heraus. Das Wellenende wartet den Aufprall ab.
func _defeat_by_charge(monster: Monster) -> void:
	_book_defeat(monster)
	monster.halt()
	_underway += 1
	var key := monster.get_instance_id()
	var at := monster.global_position
	await _fp.charge_at(at)
	_underway -= 1
	if is_instance_valid(monster):
		_shake(0.6)
		_burst(monster, 2.2)
	_spell_out(key, at)
	_check_end()


## Bogen (Späher-Baum): wie der Sturmangriff, das Monster platzt, wenn der Pfeil ankommt.
func _defeat_by_arrow(monster: Monster) -> void:
	_book_defeat(monster)
	monster.halt()
	_underway += 1
	# In den Kopf: man zielt auf das Schild darüber.
	var key := monster.get_instance_id()
	var at := monster.global_position
	await _fp.shoot_at(at + Vector3(0.0, monster.head_height(), 0.0))
	_underway -= 1
	if is_instance_valid(monster):
		if _fp.explosive:
			_shake(0.7)
			_blast(monster)
		else:
			_shake(0.3)
			_burst(monster, 2.0)
	_spell_out(key, at)
	_check_end()


## Ein Fehlschuss: knapp am Monster nahe der Bildmitte vorbei, die Rückmeldung beim Einstecken.
func _miss_with_arrow() -> void:
	var points: Array[Vector3] = []
	for monster in _hittable():
		points.append(monster.global_position + Vector3(0.0, ARROW_AIM_Y, 0.0))
	var eye := _fp.camera.global_position
	var at := FirstPersonView.nearest_to_view(eye, -_fp.camera.global_basis.z, points)
	await _fp.shoot_past(points[at] if at >= 0 else null)
	_wrong_feedback()


func _wrong_feedback() -> void:
	_flash_feedback(FLASH_WRONG)
	_shake()
	Sfx.play(&"wrong_answer")


## Das Bild zum Treffer: Explosion, Klang, „+XP" und das Monster geht.
func _burst(monster: Monster, size: float = 1.5) -> void:
	_spawn_explosion(monster.position + Vector3(0.0, 1.0, 0.0), Color(0.7, 1.0, 0.4), size)
	_leave(monster)


## Das Bild zum Treffer mit dem Explosionspfeil. Die Nachbarn zucken nur, besiegt ist allein
## das getroffene Monster.
func _blast(monster: Monster) -> void:
	_blast_at(monster)
	_leave(monster)


## Nur der Knall in der Wortfarbe, für Explosionspfeil und Wachkatapult.
func _blast_at(monster: Monster) -> void:
	var fx := Blast.new()
	fx.setup(monster.word_color(), BLAST_SCALE)
	fx.position = monster.position
	add_child(fx)
	_settle(BLAST_SETTLE)
	for other in _active:
		if other.position.distance_to(monster.position) <= BLAST_FLINCH_RADIUS:
			other.flinch(monster.global_position)


## Wachkatapult (Bollwerk): ein Monster mit gemeisterter Aufgabe wird nach einer zufälligen
## Weile abgeschossen. Trifft der Spieler vorher, zählt sein Treffer. Ein Katapulttreffer
## ist nicht beantwortet: kein Lernstand, keine Erfahrung, keine Punkte, keine Auflösung
## (monster_catapulted statt monster_defeated).
func _catapult_later(monster: Monster, gen: int) -> void:
	# process_always = false: in der Meister-Feier wartet auch das Katapult.
	var delay := randf_range(CATAPULT_DELAY_MIN, CATAPULT_DELAY_MAX)
	await get_tree().create_timer(delay, false, true).timeout
	if _finished or gen != _wave_gen or not is_instance_valid(monster) or not _active.has(monster):
		return
	var turret := _nearest_catapult(monster.global_position)
	if turret == null:
		return
	var target := catapult_lead(turret.global_position, monster.global_position + CATAPULT_AIM,
			monster.velocity())
	# Ist es beim Einschlag schon an der Mauer, kommt der Stein zu spät: kein Wurf.
	if target.z >= GOAL_Z:
		return
	_underway += 1
	var from := await FortressModel.fire(turret, target)
	var stone := CatapultStone.new()
	add_child(stone)
	stone.global_position = from
	var distance := from.distance_to(target)
	await stone.fly(target, distance * CATAPULT_LIFT, catapult_flight_time(from, target))
	stone.queue_free()
	_underway -= 1
	# Die Welle ist inzwischen vorbei (gefallene Festung): nichts mehr nachbuchen.
	if _finished or gen != _wave_gen:
		return
	if is_instance_valid(monster) and _active.has(monster):
		_shake(0.5)
		Sfx.play(&"monster_kill")
		EventBus.monster_catapulted.emit(monster.task)
		_dismiss(monster)
	else:
		# Schon getroffen oder durchgekommen: der Stein schlägt trotzdem ein.
		var fx := Blast.new()
		fx.setup(Color(0.75, 0.72, 0.66), BLAST_SCALE * 0.6)
		fx.position = target - CATAPULT_AIM
		add_child(fx)
	_check_end()


## Wie lange ein Stein von `from` nach `to` fliegt.
static func catapult_flight_time(from: Vector3, to: Vector3) -> float:
	return clampf(from.distance_to(to) * CATAPULT_TIME_PER_M, CATAPULT_TIME_MIN, CATAPULT_TIME_MAX)


## Wohin das Katapult zielt: wo das Monster nach Drehen, Ausschlagen und Flug steht. Die
## Flugzeit hängt am Ziel, zweimal nachrechnen reicht.
static func catapult_lead(from: Vector3, at: Vector3, velocity: Vector3) -> Vector3:
	var windup := FortressModel.CATAPULT_TURN_TIME + FortressModel.CATAPULT_SWING_TIME
	var target := at
	for i in 3:
		target = at + velocity * (windup + catapult_flight_time(from, target))
	return target


## Das Katapult, das dem Ziel am nächsten steht, oder null. Es wirft über FortressModel.fire.
func _nearest_catapult(target: Vector3) -> Node3D:
	var best: Node3D = null
	for turret in _catapults:
		if not is_instance_valid(turret) or not turret.is_inside_tree():
			continue
		if best == null or absf(turret.global_position.x - target.x) < absf(best.global_position.x - target.x):
			best = turret
	return best


## Was jeder Treffer nach seinem Knall tut: Klang, „+XP" und das Monster geht.
func _leave(monster: Monster) -> void:
	if _spells.leave_pile(monster.position):
		_spell_fx.pile(Vector3(monster.position.x, 0.0, monster.position.z))
	# Nicht in _spawn_explosion(): Festungsausbau und Aufschlag klingen anders.
	Sfx.play(&"monster_kill")
	# Erfahrung statt Punkte, in der Farbe ihres Rings im HUD.
	_spawn_xp_popup(monster.position + Vector3(0.0, 2.0, 0.0), monster.xp)
	monster.queue_free()


## Was ein besiegtes Monster zählt. Ohne Bild — das kommt aus _burst.
func _book_defeat(monster: Monster) -> void:
	_active.erase(monster)
	_wave_correct += 1
	_wave_played_tasks.append(_task_snapshot(monster, false))
	# Erfahrung gehört zum Profil (PlayerLevel), gespeichert wird an der Wellengrenze.
	# Der Zähler daneben ist nur für den Wellenabschluss.
	PlayerLevel.gain(monster.xp)
	_wave_xp += monster.xp
	var info := monster.monster_def.duplicate()
	info["reward"] = monster.reward
	EventBus.monster_defeated.emit(info, true)
	if str(monster.task.get("mini_boss", "")) == Monster.MINI_BOSS:
		_split_mini_boss(monster.position)
	_split_resolved(monster, false)


## Ein Splitter ist erledigt; mit dem letzten ist der Formen-Boss besiegt (ADR 0043, Punkt 3).
func _split_resolved(monster: Monster, leaked: bool) -> void:
	if str(monster.task.get("mini_boss", "")) != Monster.MINI_SPLIT or _splits_left <= 0:
		return
	_splits_left -= 1
	_split_leaked = _split_leaked or leaked
	if _splits_left == 0:
		EventBus.mini_boss_won.emit(ClozeBoss.KIND_FORMS, not _split_leaked)


## „+XP“ an der Trefferstelle.
func _spawn_xp_popup(pos: Vector3, amount: int) -> void:
	var popup := XpPopup.of(amount)
	if _fp != null:
		popup.fix_on_screen()
	popup.position = pos
	add_child(popup)
	popup.rise()


## `flash`: mit Licht-Blitz. Ohne ihn beim Auftritt eines Bosses: verlischt das Licht neben
## seinem großen Modell, stockt das Bild.
func _spawn_explosion(pos: Vector3, color: Color, scale: float, flash := true) -> void:
	var fx := Explosion.new()
	fx.setup(color, scale, flash)
	fx.position = pos
	add_child(fx)
	_settle(EXPLOSION_SETTLE)


## Hält das Wellenende `seconds` lang auf (Spielzeit) und fragt danach erneut.
func _settle(seconds: float) -> void:
	_settling += 1
	await get_tree().create_timer(seconds, false, true).timeout
	_settling -= 1
	_check_end()


## Das Monster hat die Festung erreicht und sich selbst freigegeben.
func _on_monster_reached_goal(monster: Monster) -> void:
	if not _active.has(monster):
		return
	_active.erase(monster)
	_wave_leaked += 1
	# Vor dem Niederlage-Check, damit auch das letzte Monster in der Auflösung steht.
	var snapshot := _task_snapshot(monster, true)
	_wave_leaked_tasks.append(snapshot)
	_wave_played_tasks.append(snapshot)
	_spawn_explosion(monster.position + Vector3(0.0, 1.0, 0.0), Color(1.0, 0.45, 0.12), 2.6)
	_shake(0.9)
	# Tiefer als der Kill-Sound (600 statt 809 Hz Schwerpunkt), damit beide unterscheidbar sind.
	Sfx.play(&"fortress_hit")
	var task_id := str(monster.task.get("learnable_id", ""))
	PlayerProgress.record(task_id, false, 0, float(monster.task.get("initial_confidence", -1.0)))
	# 0 ms: ein durchgelassenes Monster hat keine gemessene Antwortzeit.
	EventBus.item_reviewed.emit(task_id, false, 0)
	EventBus.fortress_damaged.emit(monster.damage)
	if monster.damage > 0:
		_wave_damaged = true
	_wave_low_hp = mini(_wave_low_hp, GameState.fortress_health)
	if GameState.fortress_health <= 0:
		_finish_wave(false)
		return
	_split_resolved(monster, true)
	_reveal_leak(monster)
	_check_end()


## Standbild wie bei einem Schreibfehler (ADR 0010, ADR 0027): Aufgabe und Lösung, solange
## das Monster an der Mauer platzt. Nicht beim Vorspulen. Die Ich-Sicht dreht sich dabei
## nicht: die Mauer liegt meist hinter dem Spieler.
func _reveal_leak(monster: Monster) -> void:
	var answers: Array = monster.task.get("accepted_answers", [])
	if _fast_resolving or answers.is_empty():
		return
	var target := monster.global_position + Vector3(0.0, 1.0, 0.0)
	_spelling.play(str(answers[0]), PackedInt32Array(),
			spelling_zoom(_fp.camera if _fp != null else _camera, target, 0.0), PackedInt32Array(),
			monster.prompt())


func _check_end() -> void:
	if _finished:
		return
	# Ein Sturmangriff oder Pfeil ist noch unterwegs: sein Aufprall ruft hierher zurück.
	if _underway > 0:
		return
	# Erst feiern, dann abrechnen: _on_celebration_finished ruft hierher zurück.
	if _celebration.is_busy() or _spelling.is_busy():
		return
	# Ein Zauber oder eine Explosion läuft noch: SpellFx.settled bzw. _settle ruft zurück.
	if _spell_fx.is_busy() or _settling > 0:
		return
	if _spawned >= _total and _active.is_empty():
		# Die Plaketten der gewonnenen Welle feiern noch im Kampf, danach zurück hierher.
		if not _wave_badges_done:
			_wave_badges_done = true
			var low := float(_wave_low_hp) / float(maxi(1, GameState.fortress_max_health))
			if _announce_badges(_badges.wave_won(low, _last_left)):
				return
		_finish_wave(true)


## Beendet die Welle und meldet ihr Ergebnis dem Gerüst. Ausbau, Auflösung und Abschluss
## zeigt das Gerüst, immer in Normaltempo.
func _finish_wave(won: bool) -> void:
	if _finished:
		return
	var result := open_wave()
	_finished = true
	if _sun_cycle != null:
		_sun_cycle.hold = false
	_set_controls(false)
	_fast_resolve_button.visible = false
	_spell_slots.visible = false
	_spells.reset_wave()
	_spell_fx.haze(false)
	_spell_fx.clear_piles()
	_view_button.visible = false
	_fast_resolve_confirm.hide()
	_slow_motion.stop()
	# Nach „Meistern“ fragt das Level ab der nächsten Welle wieder alles ab.
	_mastery_done = RunRequest.mastering() \
			and RunRequest.missing_ids(Array(RunRequest.level().get("scope", []))).is_empty()
	if _mastery_done:
		RunRequest.want_content(str(RunRequest.level().get("book", "")), [])
	# Nur ein Lauf, der rasten kann, rät dazu.
	_nothing_due = won and not _mastery_done and RunRequest.keeps_run() \
			and _generator.nothing_due(RunRequest.task_pool(), PlayerProgress.state_of)
	# Vorgewählt ist die Stufe der eben gespielten Welle.
	_difficulty_choice.preselect(_difficulty)
	_choice_open = won
	if won:
		wave_finished.emit(result)
	else:
		fortress_fell.emit(result)
