class_name BookMap
extends Control
## Buchkarte: die Units eines Buchs als Gebiete auf seiner Landkarte (ADR 0006).
## Jeder Ort zeigt Stufe (Füllung), Weg zur nächsten (Ring) und Boss-Medaille; ein Klick
## öffnet die Gebietskarte. „Lauf fortsetzen“ führt in die Unit des begonnenen Laufs (ADR 0020).
## Zahlen aus FortressTier (unit_tiers, with_term_units), Bild und Punkte über MapLayout.

@onready var _canvas: MapCanvas = %Canvas
@onready var _title: Label = %Title
@onready var _empty_hint: Label = %EmptyHint


func _ready() -> void:
	SettingsOverlay.attach(self, func() -> bool: return not _canvas.is_zooming())
	SettingsOverlay.progress_replaced.connect(func() -> void: get_tree().reload_current_scene())
	(%BackButton as Button).pressed.connect(_back_to_shelf)
	(%TestButton as Button).pressed.connect(func():
		get_tree().change_scene_to_file(RunRequest.TEST_SCENE))
	Hints.attach(%TestButton, "Für eine Arbeit üben",
			"Wörter aus beliebigen Units und Teilen auswählen, als Liste speichern und üben.")
	(%ProfileBadge as ProfileBadge).switch_pressed.connect(MapSelection.to_profile_pick.bind(self))
	_canvas.node_selected.connect(_on_unit_selected)
	_canvas.cover = true
	# Kleine Orte, die unter dem Zeiger wachsen.
	_canvas.node_radius = MapCanvas.AREA_NODE_RADIUS
	_canvas.hover_radius = MapCanvas.NODE_RADIUS
	_canvas.show_captions = false
	var books := ContentRegistry.shelf_books()
	if not MapSelection.book in books and not books.is_empty():
		MapSelection.book = books[0]
	_title.text = ContentRegistry.book_label(MapSelection.book)
	_setup_resume()
	_setup_endings()
	_canvas.setup(MapLayout.book_texture(MapSelection.book), [], [], func(_n): return {})
	# Nicht abgewartet: der Zoom soll nicht auf den Kopf warten.
	_place_header()
	# Aus einer Gebietskarte zurück: erst der Zoom aus dieser Unit, dann die Rechnung.
	if MapSelection.zoom_out:
		MapSelection.zoom_out = false
		var at: Vector2 = MapLayout.unit_points(MapLayout.data(MapSelection.book)) \
				.get(str(MapSelection.unit), Vector2.INF)
		_canvas.zoom_back_to(at)
		await _canvas.zoom_finished
	_fill()
	_canvas.appear()


## Der Knopf steht vor dem ersten Bild fest.
func _setup_resume() -> void:
	var button := %ResumeButton as Button
	var runs := RunSave.of_book(MapSelection.book, UserSettings.active_profile())
	button.visible = not runs.is_empty()
	if runs.is_empty():
		return
	# Der Knopf führt zum zuletzt gerasteten Lauf, die anderen zeigt `add_runs`.
	var saved: Dictionary = runs[0]
	var level: Dictionary = saved["level"]
	button.text = "Lauf fortsetzen · %s" % AreaMap.saved_label(saved)
	Hints.attach(button, "Lauf fortsetzen",
			"Öffnet die Unit des zuletzt gerasteten Laufs mit seinen Orten; „Fortsetzen“ startet ihn.",
			"Weitere begonnene Läufe tragen auf der Karte ein 🔥 an ihrer Unit.")
	button.pressed.connect(func() -> void:
		_on_unit_selected("%s/%d" % [MapSelection.book, int(level.get("unit", 0))]))


## Die Wahl der Mini-Bosse (ADR 0043) und der Stand der Endungen des Buchs (ADR 0032), wenn
## Wörter des Buchs welche tragen. Gezeigt werden die Arten, die mit den Aufgaben des Buchs
## auftreten können; ein Buch nur mit Fachbegriffen kennt nur den Golem.
func _setup_endings() -> void:
	var book := MapSelection.book
	var words := ContentRegistry.lexemes_scoped([book], [])
	var present := Endings.present_units(words, [book])
	var kinds: Array = [ClozeBoss.KIND_CLOZE]
	if not words.is_empty():
		kinds = MiniBoss.kinds_in(WaveGenerator.new().candidates({"scope": [book]}),
				ContentRegistry.all("cloze"))
	var button := %EndingsButton as Button
	button.visible = true
	var title := EndingSheet.label(not present.is_empty())
	button.text = "◆ " + title
	if not present.is_empty():
		var count := EndingTable.summary(present, PlayerProgress.is_mastered)
		button.text += " · %d / %d" % [count["done"], count["total"]]
	Hints.attach(button, title,
			"Welchen Mini-Bossen du begegnen willst%s." % (
				"" if present.is_empty() else ", und die Endungen als Tabelle: welche schon sitzen"),
			"" if present.is_empty() else
				"Gezählt wird jede Endung einmal, auch wenn mehrere Klassen sie teilen.")
	button.pressed.connect(func() -> void: EndingSheet.open(self, present, kinds))


## Der Kopf weicht den Orten aus, bevor er zu sehen ist — die Größen stehen erst nach
## einem Frame Layout fest.
func _place_header() -> void:
	var header: Control = %Header
	header.modulate.a = 0.0
	await get_tree().process_frame
	_canvas.place_header(header, MapLayout.unit_points(MapLayout.data(MapSelection.book)).values())
	# Steht der Kopf unten links, nimmt der Endungen-Knopf seinen Platz oben links.
	if header.anchor_top > 0.5:
		var corner := %EndingsCorner as Control
		corner.grow_vertical = Control.GROW_DIRECTION_END
		corner.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT, Control.PRESET_MODE_MINSIZE)
	header.modulate.a = 1.0


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		_back_to_shelf()


## Zurück in die Bibliothek: sie fliegt aus dem offenen Buch heraus und schlägt es zu.
func _back_to_shelf() -> void:
	MapSelection.to_shelf = true
	get_tree().change_scene_to_file(MapSelection.BOOKS_SCENE)


func _fill() -> void:
	var book := MapSelection.book
	var book_name := ContentRegistry.book_label(book)
	var drop := FortressTier.drop_of(SkillBook.bonuses())
	var tiers := FortressTier.with_term_units(FortressTier.unit_tiers(ContentRegistry.lexemes.values(),
			PlayerProgress.mastered_lexemes(), drop), ContentRegistry.terms_by_unit(),
			PlayerProgress.is_mastered, drop)
	var units: Array = book_units(tiers).get(book, [])
	_empty_hint.visible = units.is_empty()
	var layout := MapLayout.data(book)
	var nodes := nodes_for(book, units, MapLayout.unit_points(layout),
			BossRecord.wins(UserSettings.active_profile()))
	add_bonuses(nodes, book, layout, PlayerProgress.is_mastered)
	add_runs(nodes, RunSave.of_book(book, UserSettings.active_profile()))
	# Gebietskarten im Hintergrund vorladen, auch gesperrte: die Hinweiskarte zeigt sie.
	MapLayout.preload_unit_textures(book, nodes.map(func(n): return int(n["unit"])))
	_canvas.setup(MapLayout.book_texture(book), nodes, MapLayout.book_paths(layout),
			hint_lines.bind(book_name))


## Ordnet den Stand aus FortressTier.unit_tiers nach Büchern: book -> Units nach Nummer,
## je { key, unit, done, total, tier, terms }. Statisch, damit die Reihenfolge prüfbar bleibt.
static func book_units(tiers: Dictionary) -> Dictionary:
	var out := {}
	for key in tiers:
		var group: Dictionary = tiers[key]
		var book := str(group["book"])
		if not out.has(book):
			out[book] = []
		out[book].append({
			"key": str(key), "unit": int(group["unit"]),
			"done": int(group["done"]), "total": int(group["total"]),
			"tier": int(group["tier"]), "terms": bool(group.get("terms", false)),
		})
	for book in out:
		(out[book] as Array).sort_custom(func(a, b): return int(a["unit"]) < int(b["unit"]))
	return out


## Die Orte der Buchkarte: je Unit einer, mit Punkt aus map.json (oder INF) und Boss-Medaille.
## Eine Unit, die die Karte schon hat, der Inhalt aber nicht, steht gesperrt da (`missing`).
static func nodes_for(book: String, units: Array, points: Dictionary, wins: Dictionary) -> Array:
	var out: Array = []
	var present := {}
	for unit in units:
		present[str(int(unit["unit"]))] = true
	for unit in units:
		var number := int(unit["unit"])
		var won := int(wins.get(str(unit["key"]), 0))
		out.append({
			"key": str(unit["key"]), "unit": number,
			"pos": points.get(str(number), Vector2.INF),
			"glyph": str(number), "caption": BookNaming.unit_label(book, number),
			"tier": int(unit["tier"]), "done": int(unit["done"]), "total": int(unit["total"]),
			"wins": won, "medal": BossRecord.medal(won), "terms": bool(unit.get("terms", false)),
		})
	for number in points:
		if present.has(str(number)) or not str(number).is_valid_int():
			continue
		out.append({
			"key": "%s/%s" % [book, number], "unit": int(number), "pos": points[number],
			"glyph": str(number), "caption": BookNaming.unit_label(book, int(number)),
			"tier": 0, "done": 0, "total": 0, "disabled": true, "missing": true,
		})
	out.sort_custom(func(a, b): return int(a["unit"]) < int(b["unit"]))
	return out


## Hängt an jede Unit mit Boni (ContentRegistry.bonuses_of) je Bonus einen Stern
## (`bonus`, sein Anteil 0..1, BonusLevel) und für die Hinweiskarte seine Zeile
## (`bonus_lines`). Der Ring bleibt bei den Wörtern ohne Bonus (ADR 0012).
static func add_bonuses(nodes: Array, book: String, layout: Dictionary, is_mastered: Callable) -> void:
	for node in nodes:
		if bool(node.get("missing", false)):
			continue
		var shares: Array = []
		var lines: Array = []
		for bonus in ContentRegistry.bonuses_of(book, int(node["unit"])):
			var counted := BonusLevel.counts(Learnables.bonus_task_ids(bonus), is_mastered)
			shares.append(BonusLevel.share(counted))
			lines.append("%s Bonus: %s · %d von %d" % ["★" if BonusLevel.share(counted) >= 1.0 else "☆",
					BonusLevel.title(bonus, layout), int(counted["done"]), int(counted["total"])])
		if not shares.is_empty():
			node["bonus"] = shares
			node["bonus_lines"] = lines


## Markiert jede Unit mit begonnenem Lauf (RunSave.of_book, der zuletzt gerastete zuerst):
## `resting` ist die Welle, mit der der erste weitergeht, `resting_runs` nennt jeden Lauf der
## Unit (AreaMap.run_label), einen je Kampfform. MapCanvas zeichnet ein Lagerfeuer an den Ort.
static func add_runs(nodes: Array, runs: Array) -> void:
	var by_unit := {}
	for state in runs:
		var unit := int((state.get("level", {}) as Dictionary).get("unit", 0))
		if not by_unit.has(unit):
			by_unit[unit] = []
		by_unit[unit].append(state)
	for node in nodes:
		if not by_unit.has(int(node["unit"])) or bool(node.get("missing", false)):
			continue
		var unit_runs: Array = by_unit[int(node["unit"])]
		node["resting"] = int(unit_runs[0].get("next_wave", 1))
		node["resting_runs"] = unit_runs.map(func(state): return AreaMap.run_label(state))


## Die Karte am Zeiger für eine Unit: Stand, Bonus, Boss-Siege, Lauf und ihre Gebietskarte.
static func hint_lines(unit: Dictionary, book_name: String) -> Dictionary:
	var book := str(unit.get("key", "")).get_slice("/", 0)
	var unit_label := BookNaming.unit_label(book, int(unit["unit"]))
	var body := "%d von %d %s gemeistert" % [int(unit["done"]), int(unit["total"]),
			"Begriffen" if bool(unit.get("terms", false)) else "Wörtern"]
	if bool(unit.get("missing", false)):
		body = "Für %s gibt es noch keine Inhalte." % unit_label
	for line in unit.get("bonus_lines", []):
		body += "\n" + str(line)
	var wins := int(unit.get("wins", 0))
	if wins > 0:
		body += "\n👑 Boss %d× besiegt" % wins
	for run in unit.get("resting_runs", []):
		body += "\n🔥 Begonnener Lauf: %s" % str(run)
	return {
		"title": "%s, %s" % [book_name, unit_label],
		"image": MapLayout.unit_texture(book, int(unit["unit"])) if not book.is_empty() else null,
		"body": body,
	}


func _on_unit_selected(key: String) -> void:
	if _canvas.is_zooming():
		return
	MapSelection.book = key.get_slice("/", 0)
	MapSelection.unit = int(key.get_slice("/", 1))
	_canvas.zoom_into(key)
	await _canvas.zoom_finished
	MapSelection.zoom_in = true
	get_tree().change_scene_to_file(MapSelection.AREA_SCENE)
