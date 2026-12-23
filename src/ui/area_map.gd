class_name AreaMap
extends Control
## Gebietskarte: die Level einer Unit — T1 … T4, Gesamt, Boni, Wehrgang, Boss (ADR 0006,
## ADR 0035, MapLevel).
## Ein Klick markiert Orte (MapLevel.toggle), „Spielen“ startet die Auswahl als ein Level
## (MapLevel.combine, RunRequest). Begonnene Läufe der Unit (RunSave, einer je Kampfform)
## setzt „Fortsetzen“ fort; Fortsetzen, Erweitern und Verwerfen regelt ADR 0020, Nachtrag
## „Ein Platz je Unit“, und ADR 0040, Punkt 7.

const BOSS_SCENE := "res://scenes/battle/boss_fight.tscn"
const WRITING_SCENE := "res://scenes/battle/writing_boss.tscn"
## Das Gerüst; welche Form es spielt, entscheidet RunRequest.form_scene (ADR 0040).
const FIGHT_SCENE := "res://scenes/battle/fight.tscn"
## Wo der Wehrgang steht, wenn map.json keinen Punkt für ihn hat: so weit (Anteil des Bilds)
## neben dem Boss.
const RAMPART_BESIDE_BOSS := Vector2(-0.09, 0.03)
## Abstand der Wehrgänge einzelner Themen ohne eigenen Punkt, nebeneinander vor dem über alle.
const RAMPART_TOPIC_STEP := Vector2(-0.07, 0.0)
const BossFight := preload("res://src/battle/boss_fight.gd")

@onready var _canvas: MapCanvas = %Canvas
@onready var _title: Label = %Title
@onready var _book: Label = %Book
## Schild unten in der Mitte: Ort, Weg zur nächsten Stufe, Medaillon mit der Festung (Bilder
## aus `src/dev/fortress_icons.gd`). Festung, Medaillon und Aktionen blenden erst nach der
## Rechnung ein; ausgeblendet statt versteckt, damit das Schild seine Größe behält.
@onready var _fortress: Control = %Fortress
@onready var _medal: Control = %Medal
@onready var _actions: Control = %BottomRight
@onready var _fortress_bar: ProgressBar = %FortressBar
@onready var _fortress_image: TextureRect = %FortressImage
@onready var _fortress_level: Label = %FortressLevel
@onready var _play: Button = %PlayButton
@onready var _discard_run: Button = %DiscardRunButton
@onready var _cutscene: Button = %CutsceneButton
## Bei „Gesamt“: ob die Sätze aus dem Buch mitkommen (RunRequest.want_examples, ADR 0026).
@onready var _examples: Button = %ExamplesToggle
## Was ein Level abfragt: die Wörter, ihre Formen je Zeit, im Lateinischen die Deklinationen
## je Gruppe (RunRequest.want_content, WaveGenerator.CONTENT_PARTS).
@onready var _content: CheckMenu = %ContentPick
## Am Boss-Ort fragt „Spielen“, welcher Boss, wenn die Unit beide hergibt (ADR 0023).
@onready var _boss_choice: BossChoice = %BossChoice
@onready var _confirm: ConfirmDialog = %Confirm

## Überschrift über den Zeiten der Abfragewahl je Sprache.
const VERB_HEADINGS := {"la": "Konjugationen", "fr": "Konjugation", "en": "Verbformen"}
## Namen der Mini-Bosse in der Abfragewahl (MiniBoss.KINDS, ADR 0043).
const MINI_BOSS_LABELS := {"forms": "Formen-Boss", "cloze": "Lückentext-Golem",
		"duel": "Skelett-Champion"}
## Beschriftung der Teile der Abfragewahl (WaveGenerator.CONTENT_PARTS); die lateinische
## Deklination nennt LatinMorphology.group_label.
const PART_LABELS := {"pres": "Präsens", "impf": "Imperfekt", "perf": "Perfekt",
		"pqp": "Plusquamperfekt", "imp": "Imperativ", "passe_compose": "Passé composé",
		"conditionnel": "Conditionnel", "past_simple": "Simple Past",
		"past_participle": "Past Participle"}
## Wie ein begonnener Lauf heißt, der nicht der Wellenkampf ist: FightKinds `kind` -> Name.
const FORM_NAMES := {"rampart": "Wehrgang"}
## Die Spur unter dem Ring eines Ortes je Form (FightKinds `kind`); der Wellenkampf hat keine.
const FORM_COLORS := {"rampart": Color(0.66, 0.48, 1.0)}

var _levels: Array = []
## Die markierten Orte (Schlüssel aus MapLevel.levels_for), in Spielreihenfolge.
var _selected: Array = []
## Die begonnenen Läufe dieser Unit: Form (FightKinds `kind`) -> Stand (RunSave.in_unit).
var _runs: Dictionary = {}
## Kommt die Karte aus einem Kampf zurück? Dann ist markiert, was er gespielt hat.
var _from_fight := false
## Was die offene Rückfrage bei „Ja" tut.
var _on_confirmed: Callable
## Wurde beim Öffnen ein unspielbarer begonnener Lauf verworfen? (`_check_saved`)
var _pending_notice := false
## Was am Boss-Ort spielbar ist: Sätze für den Satzmeister, Vorlagen für The Rambler.
var _golem_ready := false
## Generation und Scope -> was die Abfragewahl dort hat (_show_content_pick). Der Lernstand
## ändert sich auf der Karte nicht, und jede Wahl zählt sonst den ganzen Pool neu durch.
var _present_by_scope: Dictionary = {}
## Wie `_present_by_scope`: die Mini-Bosse, die dort auftreten können (MiniBoss.kinds_in).
var _minis_by_scope: Dictionary = {}
## Hat das gewählte Level mehr als eine Art Aufgaben? Nur dann gilt die Abfragewahl.
var _parts_shown := false
var _rambler_ready := false


func _ready() -> void:
	_from_fight = MapSelection.zoom_out and RunRequest.is_level()
	SettingsOverlay.attach(self, func() -> bool: return not _canvas.is_zooming())
	SettingsOverlay.progress_replaced.connect(func() -> void: get_tree().reload_current_scene())
	(%BackButton as Button).pressed.connect(_back)
	if not MapSelection.only_unit().is_empty():
		(%BackButton as Button).text = "Menü"
	var badge := %ProfileBadge as ProfileBadge
	badge.switch_pressed.connect(MapSelection.to_profile_pick.bind(self))
	# Im Fähigkeitsbaum kann der Späherblick dazugekommen (oder verlernt) sein.
	badge.window_closed.connect(func():
			(%FirstPersonToggle as Button).visible = RunRequest.first_person_selectable())
	_canvas.node_selected.connect(_on_level_clicked)
	_play.pressed.connect(_start)
	_boss_choice.chosen.connect(_start_boss)
	_discard_run.pressed.connect(_ask_discard)
	_cutscene.pressed.connect(_play_cutscene)
	Hints.attach(_cutscene, "Szene noch einmal ansehen",
			"Deine Belohnung dafür, dass du diese Unit ganz gemeistert hast.")
	_confirm.confirmed.connect(func() -> void:
		if _on_confirmed.is_valid():
			_on_confirmed.call())
	Hints.attach(_discard_run, "Begonnenen Lauf verwerfen",
			"Danach beginnt „Spielen“ auch mit denselben Orten einen neuen Lauf.")
	_examples.button_pressed = RunRequest.wants_examples()
	_examples.toggled.connect(func(on: bool) -> void:
		RunRequest.want_examples(on)
		_hint_examples())
	_hint_examples()
	_setup_content_pick()
	# Kleine Orte, die unter dem Zeiger wachsen; den Weg zeigt das Bild selbst.
	_canvas.node_radius = MapCanvas.AREA_NODE_RADIUS
	_canvas.hover_radius = MapCanvas.NODE_RADIUS
	_canvas.path_over_image = false
	_canvas.show_captions = false
	_canvas.cover = true
	# Nur aus dem Kampf zurück: das Level bleibt danach in RunRequest stehen.
	if MapSelection.zoom_out and RunRequest.is_level():
		MapSelection.book = str(RunRequest.level().get("book", MapSelection.book))
		MapSelection.unit = int(RunRequest.level().get("unit", MapSelection.unit))
	_show_image()
	_setup_first_person_toggle()
	# Nicht abgewartet: der Zoom soll nicht auf den Kopf warten.
	_place_header()
	if MapSelection.zoom_in:
		MapSelection.zoom_in = false
		_canvas.zoom_from()
		await _canvas.zoom_finished
	elif MapSelection.zoom_out:
		# Aus dem Kampf zurück: die Karte kommt aus dem Level heraus, das gespielt wurde.
		MapSelection.zoom_out = false
		var points := MapLayout.area_points(MapLayout.data(MapSelection.book), MapSelection.unit)
		_canvas.zoom_back_to(MapCanvas.centroid(played_keys().map(
				func(k): return points.get(str(k), Vector2.INF))))
		await _canvas.zoom_finished
	_fill()
	_check_saved()
	_canvas.appear()
	for part: Control in [_fortress, _medal, _actions]:
		create_tween().tween_property(part, "modulate:a", 1.0, MapCanvas.APPEAR_TIME)
	_show_cutscene_button()
	if not _confirm.visible and UnitCutscene.is_due(MapSelection.book, MapSelection.unit):
		_play_cutscene()


## Die Cutscene der ganz gemeisterten Unit (ADR 0044): von selbst, wenn sie noch niemand
## gesehen hat, danach über den Knopf.
func _play_cutscene() -> void:
	await CutscenePlayer.play_unit(self, MapSelection.book, MapSelection.unit)
	_show_cutscene_button()


func _show_cutscene_button() -> void:
	_cutscene.visible = AchievementBook.cutscene_seen(MapSelection.book, MapSelection.unit) \
			and not UnitCutscene.id_for(MapSelection.book, MapSelection.unit).is_empty()


## Der Schalter für die Ich-Sicht steht nur da, wenn der Späherblick gelernt ist
## (RunRequest.first_person_selectable); vor dem ersten Bild entschieden.
func _setup_first_person_toggle() -> void:
	var toggle := %FirstPersonToggle as Button
	toggle.visible = RunRequest.first_person_selectable()
	toggle.button_pressed = RunRequest.wants_first_person()
	toggle.toggled.connect(RunRequest.want_first_person)
	_lock_first_person(false)


## Sperrt den Schalter, solange Boss oder Wehrgang markiert sind: sie haben eine eigene Sicht.
func _lock_first_person(locked: bool) -> void:
	var toggle := %FirstPersonToggle as Button
	toggle.disabled = locked
	if locked:
		Hints.attach(toggle, "Ich-Sicht", "Bosskampf und Wehrgang haben ihre eigene Sicht.")
	else:
		Hints.attach(toggle, "Ich-Sicht",
				"Du stehst selbst auf dem Feld: WASD zum Laufen, die Maus zum Umsehen, Enter öffnet die Eingabe.")


func _hint_examples() -> void:
	Hints.attach(_examples, "Sätze aus dem Buch",
			"Gesamt fragt auch die Sätze aus dem Buch ab." if _examples.button_pressed
					else "Gesamt fragt nur die Wörter ab.",
			"Umschalten geht jederzeit, auch in einem begonnenen Lauf.")
	Hints.refresh()


func _setup_content_pick() -> void:
	var language := ContentRegistry.book_language(MapSelection.book)
	_content.set_options(content_options(language))
	_content.set_values(RunRequest.wanted_content(MapSelection.book))
	_content.set_switch_values(RunRequest.mini_boss_kinds(MapSelection.book))
	_content.changed.connect(func() -> void:
		RunRequest.want_content(MapSelection.book, _content.values())
		var on := _content.switch_values()
		UserSettings.set_mini_boss_off(MapSelection.book, PackedStringArray(
				MiniBoss.KINDS.filter(func(kind: String) -> bool: return not kind in on)))
		_select(_selected))
	Hints.attach(_content, "Was abgefragt wird",
			("Grundformen sind die Wörter mit Genitiv, Genus und Stammformen, die übrigen "
					+ "Einträge die Endungen je Deklination und je Zeit." if language == "la"
					else "Vokabeln sind die Wörter, die übrigen Einträge ihre Formen je Zeit.")
					+ " „Meistern“ fragt nur, was den Wörtern bis zum goldenen Ring fehlt, auch ihre Formen."
					+ " Unter „Mini-Bosse“ wählst du für dieses Buch, wer jede fünfte Welle kommt;"
					+ " sind alle aus, bleibt sie eine gewöhnliche."
					+ " Grau ist, was dieses Level noch nicht hat.",
			"Umschalten geht jederzeit, auch in einem begonnenen Lauf.")


## Die Einträge der Abfragewahl einer Sprache (CheckMenu), mit Zwischenüberschriften.
static func content_options(language: String) -> Array:
	var out: Array = [{"text": "Meistern", "value": WaveGenerator.CONTENT_MASTER, "alone": true},
			{"heading": ""}]
	var heading := ""
	for part: String in WaveGenerator.content_parts(language):
		if part == WaveGenerator.CONTENT_WORDS:
			out.append({"text": "Grundformen" if language == "la" else "Vokabeln", "value": part})
			continue
		var group := "Deklinationen" if part.begins_with("decl.") \
				else str(VERB_HEADINGS.get(language, "Formen"))
		if group != heading:
			heading = group
			out.append({"heading": heading})
		out.append({"text": LatinMorphology.group_label(part) if part.begins_with("decl.")
				else str(PART_LABELS.get(part, part)), "value": part})
	out.append({"heading": "Mini-Bosse"})
	for kind: String in MiniBoss.KINDS:
		out.append({"text": MINI_BOSS_LABELS[kind], "value": kind, "switch": true})
	return out


## Die Wahl steht, wo das Level mehr als eine Art Aufgaben oder einen möglichen Mini-Boss hat;
## nicht beim Boss, im Wehrgang nur für den Golem. Gesperrt ist, was das Level nicht hat
## (Perfekt vor seiner Lektion, ein Mini-Boss ohne passende Aufgaben), „Meistern“, wenn nichts
## fehlt.
func _show_content_pick(level: Dictionary) -> void:
	var present := {}
	var minis: Array = []
	var kind := "" if level.is_empty() else str(level["kind"])
	if kind == MapLevel.KIND_RAMPART:
		minis = _rampart_minis(level)
	elif not kind.is_empty() and kind != MapLevel.KIND_BOSS:
		present = _content_present(level)
		minis = _minis_by_scope[_scope_key(level)]
	_parts_shown = present.size() > 1
	_content.visible = _parts_shown or not minis.is_empty()
	var parts: Array = WaveGenerator.content_parts(ContentRegistry.book_language(MapSelection.book))
	_content.disable_values(([WaveGenerator.CONTENT_MASTER] + parts).filter(func(part):
		return not present.has(part)) + MiniBoss.KINDS.filter(func(kind):
		return not kind in minis))


func _content_present(level: Dictionary) -> Dictionary:
	var scope := RunRequest.level_scope(level, false)
	var key := _scope_key(level)
	if not _present_by_scope.has(key):
		var generator := WaveGenerator.new()
		var present := generator.content_present({"scope": scope})
		if not RunRequest.missing_ids(Array(level.get("scope", []))).is_empty():
			present[WaveGenerator.CONTENT_MASTER] = true
		_minis_by_scope[key] = MiniBoss.kinds_in(generator.candidates({"scope": scope}),
				ContentRegistry.all("cloze"))
		_present_by_scope[key] = present
	return _present_by_scope[key]


## Der Golem, wenn ein Lückentext ganz aus den Begriffen dieses Wehrgangs besteht.
func _rampart_minis(level: Dictionary) -> Array:
	var terms := ContentRegistry.terms_of(str(level.get("book", "")), int(level.get("unit", 0)))
	var questions := TermQuiz.questions(TermQuiz.of_topics(terms, level.get("topics", [])))
	var candidates: Array = questions.map(func(q: Dictionary) -> Dictionary:
		return q.merged({"source": q["term"]}))
	return [ClozeBoss.KIND_CLOZE] \
			if not ClozeBoss.choose(ContentRegistry.all("cloze"), candidates).is_empty() else []


func _scope_key(level: Dictionary) -> String:
	return "%d %s" % [ContentRegistry.generation, RunRequest.level_scope(level, false)]


## Hat das Level nichts von dem, was die Abfragewahl will? Keine Wahl heißt alles.
func _content_empty() -> bool:
	var chosen := _content.values()
	return _parts_shown and not chosen.is_empty() \
			and chosen.all(func(part): return _content.is_value_disabled(part))


## Der Schalter steht nur bei „Gesamt“ und nur, wenn die Unit Buchsätze hat.
func _show_examples_toggle(level: Dictionary) -> void:
	_examples.visible = not level.is_empty() and str(level["kind"]) == MapLevel.KIND_ALL \
			and not ContentRegistry.examples_bonus_of(MapSelection.book, MapSelection.unit).is_empty()


## Der Kopf weicht den Orten aus, bevor er zu sehen ist (erst nach einem Frame Layout).
func _place_header() -> void:
	var header: Control = %Header
	header.modulate.a = 0.0
	await get_tree().process_frame
	# Der Weg zurück steht unten links neben dem Schild; nach oben nur, wenn dort ein Ort liegt.
	_canvas.place_header(header, MapLayout.area_points(MapLayout.data(MapSelection.book),
			MapSelection.unit).values(), true)
	header.modulate.a = 1.0


## Was vor dem Zoom dasteht: Bild und Überschrift, ohne Orte und Festung.
func _show_image() -> void:
	_book.text = ContentRegistry.book_label(MapSelection.book)
	_title.text = BookNaming.unit_label(MapSelection.book, MapSelection.unit)
	for part: Control in [_fortress, _medal, _actions]:
		part.modulate.a = 0.0
	_canvas.setup(MapLayout.unit_texture(MapSelection.book, MapSelection.unit), [], [], hint_lines)
	var ambience := MapLayout.ambience(MapLayout.data(MapSelection.book), MapSelection.unit)
	_canvas.set_ambience(ambience, MapLayout.ambience_masks(MapSelection.book, MapSelection.unit, ambience))


func _fill() -> void:
	var book := MapSelection.book
	var unit := MapSelection.unit
	var layout := MapLayout.data(book)
	_levels = levels_of(book, unit, layout)
	var lexemes := ContentRegistry.lexemes.values()
	var mastered := PlayerProgress.mastered_lexemes()
	var drop := FortressTier.drop_of(SkillBook.bonuses())
	var units := FortressTier.with_term_units(FortressTier.unit_tiers(lexemes, mastered, drop),
			ContentRegistry.terms_by_unit(), PlayerProgress.is_mastered, drop)
	var parts := FortressTier.part_tiers(lexemes, mastered, ContentRegistry.part_of, drop)
	var fortress := fortress_state(units.get("%s/%d" % [book, unit], {}), drop)
	_fortress_bar.value = float(fortress["share"])
	(%Before as Label).text = str(fortress["before"])
	(%Count as Label).text = str(fortress["count"])
	(%After as Label).text = str(fortress["after"])
	_fortress_level.text = str(fortress["tier"])
	_fortress_image.texture = fortress_image(int(fortress["tier"]))
	var group: Dictionary = units.get("%s/%d" % [book, unit], {})
	if bool(group.get("terms", false)):
		group = TermQuiz.counts(ContentRegistry.terms_of(book, unit), PlayerProgress.is_mastered,
				PlayerProgress.has_seen)
		group["terms"] = true
	var hint := fortress_hint(group)
	Hints.attach(_fortress, str(hint["title"]), str(hint["body"]), str(hint["note"]))
	var wins := int(BossRecord.wins(UserSettings.active_profile()).get("%s/%d" % [book, unit], 0))
	_golem_ready = has_boss_sentences(book, unit)
	_rambler_ready = WritingBoss.can_start_with(ApiKeys.available(), ["%s/%d" % [book, unit]])
	var nodes := nodes_for(_levels, units, parts, wins, _golem_ready or _rambler_ready,
			MapLayout.area_points(layout, unit), bonus_counts(ContentRegistry.bonuses_of(book, unit)),
			rampart_counts(_levels, ContentRegistry.terms_of(book, unit), drop))
	for node: Dictionary in nodes:
		if bool(node.get("boss", false)):
			node["rambler"] = _rambler_ready
	_canvas.setup(MapLayout.unit_texture(book, unit), nodes, MapLayout.area_paths(layout, unit),
			hint_lines)
	_load_saved()
	_select(_initial_selection(nodes))


## Was beim Öffnen markiert ist: aus einem Kampf zurück, was er gespielt hat; sonst der
## zuletzt gerastete Lauf der Unit, sonst die Auswahl des letzten Laufs in dieser Unit.
func _initial_selection(nodes: Array) -> Array:
	var last := _last_played(nodes)
	if _from_fight and not last.is_empty():
		return last
	var resting := _latest_run()
	if not resting.is_empty():
		return _keys_of(resting)
	return last


## Die Orte des letzten Laufs, wenn er in dieser Unit war und sie noch offen sind.
func _last_played(nodes: Array) -> Array:
	if not RunRequest.is_level():
		return []
	var last := RunRequest.level()
	if str(last.get("book", "")) != MapSelection.book or int(last.get("unit", 0)) != MapSelection.unit:
		return []
	var open := {}
	for node in nodes:
		if not bool(node.get("disabled", false)):
			open[str(node["key"])] = true
	return played_keys().filter(func(k): return open.has(str(k)))


## Die Orte, die der letzte Lauf gespielt hat (MapLevel.combine: `keys`, ältere nur `key`).
static func played_keys() -> Array:
	var last := RunRequest.level()
	if last.has("keys"):
		return Array(last["keys"])
	var key := str(last.get("key", ""))
	return [] if key.is_empty() else [key]


## Die Level der Unit samt ihren Boni, die ihren Titel aus der Karte haben (BonusLevel.title).
## Einen Wehrgang je Thema gibt es nur, wenn die Karte für eines davon einen Punkt hat.
static func levels_of(book: String, unit: int, layout: Dictionary) -> Array:
	var bonuses: Array = []
	for bonus in ContentRegistry.bonuses_of(book, unit):
		var named: Dictionary = bonus.duplicate()
		named["title"] = BonusLevel.title(bonus, layout)
		bonuses.append(named)
	var topics := ContentRegistry.term_topics(book, unit)
	var points := MapLayout.area_points(layout, unit)
	var split := topics.any(func(topic): return points.has(
			"%s/%s" % [MapLevel.RAMPART_KEY, topic["id"]]))
	return MapLevel.levels_for(book, unit, part_count(book, unit, layout), bonuses, topics, split)


## Stand je Wehrgang: Schlüssel -> FortressTier.term_group über seine Themen.
static func rampart_counts(levels: Array, terms: Array, drop: int = 0) -> Dictionary:
	var out := {}
	for level: Dictionary in levels:
		if str(level["kind"]) == MapLevel.KIND_RAMPART:
			out[str(level["key"])] = FortressTier.term_group(
					TermQuiz.of_topics(terms, level.get("topics", [])), PlayerProgress.is_mastered, drop,
					PlayerProgress.has_seen)
	return out


## Stand je Bonus: Scope-Schlüssel -> { done, total } (BonusLevel.counts) aus dem Lernstand.
static func bonus_counts(bonuses: Array) -> Dictionary:
	var out := {}
	for bonus in bonuses:
		out[str(bonus["key"])] = BonusLevel.counts(Learnables.bonus_task_ids(bonus),
				PlayerProgress.is_mastered)
	return out


## Wie viele Teil-Level die Unit zeigt: das Maximum aus Inhalt und Kartenstationen. Leere
## stehen gesperrt da.
static func part_count(book: String, unit: int, layout: Dictionary) -> int:
	var parts := ContentRegistry.parts_for(book, unit)
	if parts <= 0:
		return 0
	return maxi(parts, MapLayout.area_parts(layout, unit))


## Die Orte der Gebietskarte, einer je Level; ein Teil ohne Wörter ist gesperrt. `terms` ist
## der Stand der Begriffe je Wehrgang (rampart_counts).
static func nodes_for(levels: Array, units: Dictionary, parts: Dictionary, wins: int,
		boss_ready: bool, points: Dictionary, bonuses: Dictionary = {},
		terms: Dictionary = {}) -> Array:
	var out: Array = []
	var topic_number := 0
	for level in levels:
		var kind := str(level["kind"])
		var counts := MapLevel.counts_of(level, units, parts, bonuses)
		var node := {
			"key": str(level["key"]), "kind": kind, "unit": int(level["unit"]),
			"unit_label": BookNaming.unit_label(str(level["book"]), int(level["unit"])),
			"pos": points.get(str(level["key"]), Vector2.INF),
			"caption": str(level["label"]),
			"tier": MapLevel.tier_of(level, units, parts),
			"done": int(counts["done"]), "total": int(counts["total"]),
		}
		var form := str(MapLevel.form_of(level)["kind"])
		if FORM_COLORS.has(form):
			node["accent"] = FORM_COLORS[form]
		match kind:
			MapLevel.KIND_PART:
				node["glyph"] = BookNaming.part_glyph(str(level["book"]), int(level["unit"]),
						int(level["part"]))
				if int(counts["total"]) == 0:
					node["disabled"] = true
			MapLevel.KIND_ALL:
				node["glyph"] = "★"
			MapLevel.KIND_BONUS:
				node["glyph"] = "+"
				node["caption"] = "Bonus"
				node["title"] = str(level["label"])
			MapLevel.KIND_BOSS:
				node["glyph"] = "💀"
				node["picture"] = true
				node["boss"] = true
				node["wins"] = wins
				node["medal"] = BossRecord.medal(wins)
				node["disabled"] = not boss_ready
			MapLevel.KIND_RAMPART:
				var own: Dictionary = terms.get(str(level["key"]), {})
				node["done"] = int(own.get("done", 0))
				node["total"] = int(own.get("total", 0))
				node["tier"] = int(own.get("tier", 0))
				node["started"] = int(own.get("started", 0))
				# Nur ohne Wörter kommt die Festung der Unit aus den Begriffen.
				node["builds_fortress"] = bool((units.get("%s/%d" % [level["book"],
						int(level["unit"])], {}) as Dictionary).get("terms", false))
				node["topic"] = not (level.get("topics", []) as Array).is_empty()
				# Themen zählen wie Teile, der Wehrgang über alle ist ★ wie Gesamt.
				if node["topic"]:
					topic_number += 1
					node["glyph"] = str(topic_number)
				else:
					node["glyph"] = "★"
				var boss_at: Vector2 = points.get("boss", Vector2.INF)
				if node["pos"] == Vector2.INF and boss_at != Vector2.INF and not node["topic"]:
					node["pos"] = boss_at + RAMPART_BESIDE_BOSS
		out.append(node)
	_place_topic_ramparts(out)
	return out


## Wehrgänge einzelner Themen ohne eigenen Punkt stehen in einer Reihe neben dem über alle.
static func _place_topic_ramparts(nodes: Array) -> void:
	var anchor := Vector2.INF
	for node: Dictionary in nodes:
		if str(node["key"]) == MapLevel.RAMPART_KEY:
			anchor = node["pos"]
	if anchor == Vector2.INF:
		return
	var step := 0
	for node: Dictionary in nodes:
		if bool(node.get("topic", false)) and node["pos"] == Vector2.INF:
			step += 1
			node["pos"] = (anchor + RAMPART_TOPIC_STEP * step).clamp(Vector2.ZERO, Vector2.ONE)


## Die Festung der ganzen Unit im Schild. `share` ist der Weg zur nächsten Stufe (0..1), auf
## der höchsten voll. `drop` und `group` wie bei FortressTier.unit_tiers.
static func fortress_state(group: Dictionary, drop: int = 0) -> Dictionary:
	var done := int(group.get("done", 0))
	var total := int(group.get("total", 0))
	var tier := int(group.get("tier", 0))
	var next := FortressTier.next_threshold(done, total, drop)
	if next.is_empty():
		return {"tier": tier, "before": "Höchste Stufe" if total > 0 else "", "count": "",
				"after": "", "share": 1.0 if total > 0 else 0.0}
	var needed := int(next["needed"])
	var noun := "Wort" if needed == 1 else "Wörter"
	if bool(group.get("terms", false)):
		noun = "Begriff" if needed == 1 else "Begriffe"
	var from := 0
	if tier > 0:
		from = FortressTier.words_for(tier, total, drop)
	var span := maxi(1, done + needed - from)
	return {
		"tier": tier,
		"before": "Noch",
		"count": str(needed),
		"after": "%s bis Stufe %d" % [noun, int(next["tier"])],
		"share": clampf(float(done - from) / float(span), 0.0, 1.0),
	}


## Der Hinweis am Schild: wann ein Wort oder Begriff zählt, dazu der Stand. `group` wie bei
## fortress_state, bei Begriffen mit `started` (TermQuiz.counts).
static func fortress_hint(group: Dictionary) -> Dictionary:
	var done := int(group.get("done", 0))
	var total := int(group.get("total", 0))
	if bool(group.get("terms", false)):
		var note := "%d von %d Begriffen gemeistert" % [done, total]
		if int(group.get("started", 0)) > 0:
			note += ", %d angefangen" % int(group["started"])
		return {"title": "Deine Festung wächst mit den Begriffen",
				"body": "Ein Begriff ist gemeistert, wenn jede seiner Aufgaben sitzt, also ab 80 % "
				+ "Lernstand. Am schnellsten geht das mit einem Tag Abstand zwischen den Runden.",
				"note": note}
	return {"title": "Deine Festung wächst mit den Wörtern",
			"body": "Ein Wort ist gemeistert, wenn jede seiner Aufgaben sitzt, also ab 80 % "
			+ "Lernstand: beide Richtungen, bei unregelmäßigen Verben auch die Formen. Am "
			+ "schnellsten geht das mit einem Tag Abstand zwischen den Runden.",
			"note": "%d von %d Wörtern gemeistert" % [done, total]}


## Das Bild der Festung einer Stufe (72 px); über der höchsten die höchste.
static func fortress_image(tier: int) -> Texture2D:
	return load("res://assets/ui/fortress/tiers/tier_%d.webp" % clampi(tier, 0, FortressTier.THRESHOLDS_PERCENT.size())) as Texture2D


static func hint_lines(node: Dictionary) -> Dictionary:
	var unit_label := str(node.get("unit_label", ""))
	# Auf der Gebietskarte ist die Unit klar, der Titel nennt nur den Ort.
	var title := str(node.get("caption", ""))
	if bool(node.get("boss", false)):
		if bool(node.get("disabled", false)):
			return {"title": title, "body": "Für %s gibt es noch keine Sätze." % unit_label}
		var wins := int(node.get("wins", 0))
		var medal := int(node.get("medal", 0))
		var body := "Der Satzmeister prüft ganze Sätze aus %s." % unit_label
		if bool(node.get("rambler", false)):
			body += "\nOder The Rambler: eine Summary schreiben."
		if wins == 0:
			body += "\nNoch nicht besiegt."
		else:
			body += "\n👑 %d× besiegt · %s" % [wins, BossRecord.MEDAL_NAMES[medal]]
			if medal < BossRecord.MEDAL_WINS.size():
				body += " (%s ab %d Siegen)" % [BossRecord.MEDAL_NAMES[medal + 1],
						int(BossRecord.MEDAL_WINS[medal])]
		return {"title": title, "body": body}
	var done := int(node.get("done", 0))
	var total := int(node.get("total", 0))
	if str(node.get("kind", "")) == MapLevel.KIND_RAMPART:
		var body := "%d von %d Begriffen gemeistert" % [done, total]
		if not bool(node.get("topic", false)):
			body = "Alle Begriffe · %d von %d gemeistert" % [done, total]
		var started := int(node.get("started", 0))
		if started > 0:
			body += ", %d angefangen" % started
		if done >= total:
			body += "\nAlles gemeistert ✨"
		elif not bool(node.get("builds_fortress", false)):
			body += "\nZählt nicht zur Festung."
		return {"title": title, "body": body}
	if str(node.get("kind", "")) == MapLevel.KIND_BONUS:
		var body := "%d von %d Aufgaben gemeistert" % [done, total]
		body += "\nAlles gemeistert ✨" if done >= total else "\nZählt nicht zur Festung."
		return {"title": "Bonus: %s" % str(node.get("title", "")), "body": body}
	if bool(node.get("disabled", false)):
		return {"title": title, "body": "Für %s gibt es noch keine Inhalte." % str(node.get("caption", ""))}
	var body := ""
	if str(node.get("kind", "")) == MapLevel.KIND_ALL:
		# Gesamt ist die ganze Unit, ihre Stufe steht oben im Kopf.
		body = "Alle Wörter aus %s · %d von %d gemeistert" % [unit_label, done, total]
	else:
		# Der Ring ist der Meisterungsstand, nicht die Festungsstufe (MapCanvas.RING_GOLD).
		var missing := total - done
		body = "%d von %d Wörtern gemeistert" % [done, total]
		body += "\nAlles gemeistert ✨" if missing <= 0 \
				else "\nNoch %d %s bis zum goldenen Ring, „Meistern“ übt genau %s" % [
				missing, "Wort" if missing == 1 else "Wörter", "das" if missing == 1 else "die"]
	return {"title": title, "body": body}


## Gibt die Unit dem Satzmeister mindestens einen Satz?
static func has_boss_sentences(book: String, unit: int) -> bool:
	var boss := ContentRegistry.get_entry("bosses", BossFight.BOSS_ID)
	if boss.is_empty():
		return false
	var base := SentenceSelector.pool_for_scope(["%s/%d" % [book, unit]], [])
	return not SentenceSelector.new().candidates(SentenceSelector.pool_for_boss(boss, base)).is_empty()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		_back()
	elif event.is_action_pressed("ui_accept") and not _play.disabled:
		get_viewport().set_input_as_handled()
		_start()


## Zurück zur Buchkarte, als Zoom heraus — die Umkehrung des Wegs herein.
func _back() -> void:
	if _canvas.is_zooming():
		return
	# Ohne Buchwahl (MapSelection.only_unit) geht es zurück ins Menü.
	if not MapSelection.only_unit().is_empty():
		get_tree().change_scene_to_file(MapSelection.BOOKS_SCENE)
		return
	_canvas.zoom_out()
	await _canvas.zoom_finished
	MapSelection.zoom_out = true
	get_tree().change_scene_to_file(MapSelection.BOOK_SCENE)


func _on_level_clicked(key: String) -> void:
	if _canvas.is_zooming():
		return
	_select(MapLevel.toggle(_levels, _selected, key))


## Markiert `keys` auf der Karte und stellt „Spielen“ danach: gesperrt ohne Auswahl, der
## Hinweis sagt, was gespielt wird.
func _select(keys: Array) -> void:
	_selected = keys
	_canvas.set_selected(keys)
	var level := MapLevel.combine(_levels, keys)
	var boss := not level.is_empty() and str(level["kind"]) == MapLevel.KIND_BOSS
	var rampart := not level.is_empty() and str(level["kind"]) == MapLevel.KIND_RAMPART
	_play.disabled = level.is_empty() or (boss and not (_golem_ready or _rambler_ready))
	_lock_first_person(boss or rampart)
	_show_examples_toggle(level)
	_show_content_pick(level)
	var nothing := _content_empty()
	_play.disabled = _play.disabled or nothing
	var resumes := _resumes(keys)
	_play.text = "Fortsetzen" if resumes else "Spielen"
	_discard_run.visible = resumes
	var run := _run_for(level)
	var notes: Array = []
	if not run.is_empty() and not resumes:
		notes.append("Begonnener Lauf: %s" % saved_label(run))
	if not level.is_empty():
		for state: Dictionary in _runs.values():
			if state != run:
				notes.append("Dein begonnener Lauf (%s) bleibt liegen." % saved_label(state))
	var note := "\n".join(notes)
	if nothing and WaveGenerator.CONTENT_MASTER in _content.values():
		Hints.attach(_play, "Spielen", "Hier ist schon alles gemeistert.",
				"Wähle unter „Meistern ▾“ etwas anderes oder ein anderes Level.")
	elif nothing:
		Hints.attach(_play, "Spielen", "Was du unter „%s“ gewählt hast, gibt es hier noch nicht."
				% _content.text.trim_suffix(" ▾"), "Wähle mehr dazu oder ein späteres Level.")
	elif level.is_empty():
		Hints.attach(_play, "Spielen", "Wähle auf der Karte, was du spielen willst.",
				"Mehrere Teile und Boni lassen sich zusammen markieren; Gesamt und Boss stehen allein.")
	elif resumes:
		var added := _added_labels(keys)
		Hints.attach(_play, "Fortsetzen", "Der begonnene Lauf geht weiter: %s." % saved_label(run),
				"" if added.is_empty() else "Neu dabei: %s" % ", ".join(added))
	else:
		Hints.attach(_play, "Spielen", str(level["label"]), note)


## Setzt diese Auswahl den begonnenen Lauf ihrer Form fort, auch erweitert?
func _resumes(keys: Array) -> bool:
	return RunSave.continues(_run_for(MapLevel.combine(_levels, keys)), MapSelection.unit, keys,
			_levels)


## Die Namen der Orte, um die die Auswahl den begonnenen Lauf erweitert.
func _added_labels(keys: Array) -> Array:
	var added := RunSave.added(_run_for(MapLevel.combine(_levels, keys)), keys, _levels)
	return _levels.filter(func(l): return str(l["key"]) in added) \
			.map(func(l): return str(l["label"]))


## Der begonnene Lauf, den `level` fortsetzen oder verwerfen würde: der Platz seiner Form.
## Leer ohne Auswahl, am Boss und bei einem Lauf nur aus Boni, die keinen Platz haben.
func _run_for(level: Dictionary) -> Dictionary:
	if level.is_empty() or str(level["kind"]) == MapLevel.KIND_BOSS or not RunSave.keeps(level):
		return {}
	return _runs.get(str(MapLevel.form_of(level)["kind"]), {})


## Der zuletzt gerastete Lauf der Unit, leer ohne.
func _latest_run() -> Dictionary:
	var latest := {}
	for state: Dictionary in _runs.values():
		if latest.is_empty() or int(state.get("saved_at", 0)) > int(latest.get("saved_at", 0)):
			latest = state
	return latest


static func _keys_of(state: Dictionary) -> Array:
	return Array((state.get("level", {}) as Dictionary).get("keys", []))


## „Unit 4, Welle 23", „Unit 4, Wehrgang, Welle 3" — wo der begonnene Lauf steht.
static func saved_label(state: Dictionary) -> String:
	var level: Dictionary = state.get("level", {})
	return "%s, %s" % [BookNaming.unit_label(str(level.get("book", "")),
			int(level.get("unit", 0))), run_label(state)]


## „Welle 23", „Wehrgang, Welle 3" — der begonnene Lauf ohne seine Unit.
static func run_label(state: Dictionary) -> String:
	var form := str(MapLevel.form_of(state.get("level", {}))["kind"])
	var wave := "Welle %d" % int(state.get("next_wave", 1))
	return "%s, %s" % [FORM_NAMES[form], wave] if FORM_NAMES.has(form) else wave


## Liest die begonnenen Läufe dieser Unit. Lässt sich einer nicht mehr spielen (ein Ort ist
## weg, die App zu alt), wird er verworfen, und die Karte sagt es (`_check_saved`).
func _load_saved() -> void:
	var profile := UserSettings.active_profile()
	_runs = RunSave.in_unit(MapSelection.book, MapSelection.unit, profile)
	for form: String in _runs.keys():
		var state: Dictionary = _runs[form]
		if _keys_of(state).is_empty() or not RunSave.resumable_level(state, _levels).is_empty():
			continue
		RunSave.discard(MapSelection.book, MapSelection.unit, profile, form)
		_runs.erase(form)
		_pending_notice = true


## Sagt, dass ein begonnener Lauf verworfen wurde, sobald die Karte steht.
func _check_saved() -> void:
	if not _pending_notice:
		return
	_pending_notice = false
	_on_confirmed = Callable()
	_confirm.inform("Lauf verworfen",
			"Dein begonnener Lauf in dieser Unit lässt sich nicht mehr fortsetzen: die Inhalte "
			+ "haben sich geändert. Der nächste Lauf beginnt neu.")


func _ask_discard() -> void:
	var run := _run_for(MapLevel.combine(_levels, _selected))
	if run.is_empty():
		return
	_on_confirmed = func() -> void:
		_discard(run)
		_select(_selected)
	_confirm.ask("Lauf verwerfen?",
			"Dein begonnener Lauf (%s) geht verloren." % saved_label(run),
			"Verwerfen", "Behalten")


## Verwirft den begonnenen Lauf `run`; die der anderen Formen bleiben.
func _discard(run: Dictionary) -> void:
	var form := str(MapLevel.form_of(run["level"])["kind"])
	RunSave.discard(MapSelection.book, MapSelection.unit, UserSettings.active_profile(), form)
	_runs.erase(form)


## Am Boss-Ort: der eine Boss, den die Unit hergibt, oder die Wahl zwischen beiden.
func _ask_boss(level: Dictionary) -> void:
	if _golem_ready and _rambler_ready:
		_boss_choice.ask()
	else:
		_launch(level, {}, WRITING_SCENE if _rambler_ready and not _golem_ready else "")


func _start_boss(writing: bool) -> void:
	var level := MapLevel.combine(_levels, _selected)
	if level.is_empty() or str(level["kind"]) != MapLevel.KIND_BOSS:
		return
	_launch(level, {}, WRITING_SCENE if writing else "")


func _start() -> void:
	var level := MapLevel.combine(_levels, _selected)
	if level.is_empty() or _canvas.is_zooming() or _confirm.visible or _boss_choice.visible:
		return
	var run := _run_for(level)
	if str(level["kind"]) == MapLevel.KIND_BOSS:
		_ask_boss(level)
	elif run.is_empty():
		_launch(level)
	elif _resumes(_selected):
		var resume := run.duplicate(true)
		resume["added"] = RunSave.added(run, _selected, _levels)
		_launch(level, resume)
	else:
		_on_confirmed = func() -> void:
			_discard(run)
			_launch(level)
		_confirm.ask("Neuer Lauf?",
				"Dies startet einen neuen Lauf. Dein begonnener Lauf (%s) geht verloren."
				% saved_label(run), "Neuer Lauf", "Zurück")


## Startet den Kampf mit `level`; `resume` ist der begonnene Lauf, den er fortsetzt.
## `scene` ersetzt die Szene, die sich aus der Art des Levels ergibt.
func _launch(level: Dictionary, resume: Dictionary = {}, scene := "") -> void:
	if level.is_empty():
		return
	RunRequest.start_level(level, resume)
	_play.disabled = true
	_canvas.zoom_into_all(level["keys"])
	_fade_out_hud()
	await _canvas.zoom_finished
	await _present_dark()
	if scene.is_empty() and str(level["kind"]) == MapLevel.KIND_BOSS:
		scene = BOSS_SCENE
	elif scene.is_empty():
		scene = FIGHT_SCENE
	get_tree().change_scene_to_file(scene)


## Kopfleiste und Schatten gehen mit ins Dunkel: während der Kampf lädt und vorwärmt
## (FxWarmup), steht das letzte gezeichnete Bild.
func _fade_out_hud() -> void:
	var tw := create_tween().set_parallel(true)
	for node: CanvasItem in [$Hud, $Shade]:
		tw.tween_property(node, "modulate:a", 0.0, MapCanvas.ZOOM_IN_TIME) \
				.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)


## Wartet, bis das dunkle Bild mit dem Ladebalken gezeichnet ist; `change_scene_to_file` lädt
## im selben Frame.
func _present_dark() -> void:
	for node: CanvasItem in [$Hud, $Shade]:
		node.modulate.a = 0.0
	(%Loading as WarmupProgress).start()
	await get_tree().process_frame
	await get_tree().process_frame
