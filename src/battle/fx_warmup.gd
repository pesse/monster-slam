class_name FxWarmup
extends RefCounted
## Zeigt beim Kampfstart hinter dem Schleier einmal alles, was sonst mitten im Kampf zum
## ersten Mal Shader übersetzen oder Zeichen rastern würde (CONVENTIONS „Fallen“). Ein
## Punktlicht zwingt auch Boden, Burg und Monster in eine zweite Variante. Übersetzt wird nur,
## was im Bild steht, deshalb liegt alles vor der Kamera.

## So viele Bilder bleibt alles stehen: eins für Shader und Schrift, eins für die ersten
## Partikel (sie erscheinen erst im Bild nach dem Ausstoß), der Rest ist Reserve.
const FRAMES := 4
## In so vielen Stücken kommt alles ins Bild, je BATCH_FRAMES Bilder lang; was schon steht,
## bleibt bis zum Ende. Dazwischen meldet `progress` den Stand.
const BATCHES := 8
const BATCH_FRAMES := 1
## Anteil am Fortschritt für das erste Bild mit Licht und Explosion allein; den Rest teilen
## sich die Stücke.
const LIGHT_SHARE := 0.5

const MONSTER_SCENE := preload("res://scenes/entities/monster.tscn")

## Die Zeichen, die ein Schild oder aufsteigender Text zeigen kann.
const GLYPHS := "ABCDEFGHIJKLMNOPQRSTUVWXYZÄÖÜ abcdefghijklmnopqrstuvwxyzäöüß 0123456789 +-.,:;!?'’…()/✓🏰"

## Größe der Explosion: die größte im Kampf, damit ihr Licht jedes Material im Feld trifft.
const EXPLOSION_SCALE := 3.0
## So tief (m) unter dem Boden liegt der Punkt aus `hidden_point`.
const HIDDEN_DEPTH := 6.0
## Dort sucht `hidden_point` den Boden: Anteil der Bildhöhe von oben, unter der Bildmitte,
## damit auch eine waagerechte Ich-Sicht ihn trifft.
const HIDDEN_SCREEN_Y := 0.85

## Wer den Fortschritt von `run` zeigt, (k: float von 0 bis 1) -> void; leer: niemand.
static var progress := Callable()
## Abschnitt des Fortschritts (von, bis), auf den `report` sein `k` abbildet.
static var span := Vector2(0.0, 1.0)


## Stellt `extras` und die Effekte bei `at` unter `parent` auf, Stück für Stück, wartet und
## räumt wieder ab. `monster_defs`: die Monster-Definitionen, deren Modelle vorkommen können;
## `screen_sized`: ihre Schilder in fester Bildgröße wie in der Ich-Sicht.
static func run(parent: Node3D, at: Vector3, monster_defs: Array, extras: Array[Node3D] = [],
		screen_sized := false) -> void:
	var shown: Array[Node3D] = []
	var fx := Explosion.new()
	fx.setup(Color.WHITE, EXPLOSION_SCALE)
	fx.position = at
	parent.add_child(fx)
	# Die Explosion verlischt nach Spielzeit; ihr Licht muss jedes Stück treffen.
	var light := _flash(at)
	parent.add_child(light)
	shown.append(light)
	var steps: Array[Callable] = []
	for def in monster_defs:
		steps.append(func() -> Array[Node3D]:
			# Gemeistert: durchsichtige Materialien, eigene Shader-Variante.
			return [_monster(parent, def, at, screen_sized, false),
					_monster(parent, def, at, screen_sized, true)])
	for node in extras:
		steps.append(func() -> Array[Node3D]:
			node.position = at
			parent.add_child(node)
			return [node])
	# Wer den Kampf mitten im Vorwärmen verlässt: was noch nicht steht, gleich mit frei.
	var drop_pending := func() -> void:
		for node in extras:
			if is_instance_valid(node) and node.get_parent() == null:
				node.free()
	parent.tree_exiting.connect(drop_pending, CONNECT_ONE_SHOT)
	var batches := mini(BATCHES, steps.size())
	report(0.0)
	await _frames(1)
	report(LIGHT_SHARE)
	for b in batches:
		if not is_instance_valid(parent) or not parent.is_inside_tree():
			break
		for i in range(_share(steps.size(), b, batches), _share(steps.size(), b + 1, batches)):
			shown.append_array(steps[i].call())
		await _frames(BATCH_FRAMES)
		report(lerpf(LIGHT_SHARE, 1.0, float(b + 1) / batches))
	report(1.0)
	await _frames(maxi(0, FRAMES - BATCH_FRAMES))
	# Die Explosion gibt sich selbst frei (sie wartet auf ihren Timer); nur ausblenden.
	if is_instance_valid(fx):
		fx.visible = false
	for node in shown:
		if is_instance_valid(node):
			node.queue_free()
	if is_instance_valid(parent) and parent.tree_exiting.is_connected(drop_pending):
		parent.tree_exiting.disconnect(drop_pending)


## Wie `run`, aber verdeckt unter dem Boden (`hidden_point`), mitten im Kampf: `nodes`
## FRAMES Bilder lang, dann frei. Ohne Punkt im Bild werden sie nur freigegeben.
static func run_hidden(parent: Node3D, camera: Camera3D, nodes: Array[Node3D]) -> void:
	var at := hidden_point(camera)
	if not at.is_finite():
		for node in nodes:
			node.free()
		return
	var light := _flash(at, HIDDEN_DEPTH * 0.5)
	light.position = at
	parent.add_child(light)
	for node in nodes:
		if node is LightningBolt:
			# Der Blitz fällt von HEIGHT über seinem Ziel: Ziel so tief, dass er ganz unten bleibt.
			(node as LightningBolt).setup(at - Vector3(0.0, LightningBolt.HEIGHT, 0.0))
		node.position = at
		parent.add_child(node)
	await frames()
	light.queue_free()
	for node in nodes:
		if is_instance_valid(node):
			node.queue_free()


## Ein Punkt HIDDEN_DEPTH unter dem Boden (y = 0), den `camera` im Bild hat, den der Boden
## aber verdeckt; Vector3.INF, wenn sie den Boden dort nicht sieht.
static func hidden_point(camera: Camera3D) -> Vector3:
	if camera == null or not camera.is_inside_tree():
		return Vector3.INF
	var rect := camera.get_viewport().get_visible_rect()
	var screen := Vector2(rect.size.x * 0.5, rect.size.y * HIDDEN_SCREEN_Y)
	var origin := camera.project_ray_origin(screen)
	var dir := camera.project_ray_normal(screen)
	if dir.y > -0.05 or origin.y <= 0.0:
		return Vector3.INF
	var point := origin + dir * ((origin.y + HIDDEN_DEPTH) / -dir.y)
	return point if camera.is_position_in_frustum(point) else Vector3.INF


## Das Licht der Explosion aus `run` (Explosion, Licht-Blitz), ohne Verlöschen; `reach` (m)
## ersetzt seine Reichweite.
static func _flash(at: Vector3, reach := 10.0 * EXPLOSION_SCALE) -> OmniLight3D:
	var light := OmniLight3D.new()
	light.light_energy = 9.0 * EXPLOSION_SCALE
	light.omni_range = reach
	light.position = at + Vector3(0.0, 1.0, 0.0)
	return light


## Wo Stück `b` von `batches` in `count` Schritten beginnt.
static func _share(count: int, b: int, batches: int) -> int:
	return floori(float(count * b) / batches)


static func report(k: float) -> void:
	if progress.is_valid():
		progress.call(lerpf(span.x, span.y, k))


## FRAMES Bilder abwarten und dabei `progress` melden (process_frame und nicht
## frame_post_draw: das kommt kopflos nicht verlässlich, und gezeichnet wird ohnehin am Ende
## jedes Bilds).
static func frames() -> void:
	for i in FRAMES:
		await _frames(1)
		report(float(i + 1) / FRAMES)


static func _frames(count: int) -> void:
	var tree := Engine.get_main_loop() as SceneTree
	for i in count:
		await tree.process_frame


## Die Monster-Definitionen mit Modell — jede Art, die ein Kampf zeigen kann.
static func monster_defs() -> Array:
	return ContentRegistry.all("monsters").filter(
			func(def: Dictionary) -> bool: return not str(def.get("model", "")).is_empty())


## Ein stehendes Monster aus derselben Szene wie im Kampf, ohne Tempo. Das Schild zeigt auch
## die Zeile der Alternativen (eigene Schriftgröße).
static func _monster(parent: Node3D, def: Dictionary, at: Vector3, screen_sized: bool,
		mastered: bool) -> Node3D:
	var monster := MONSTER_SCENE.instantiate() as Monster
	# Ziel weit hinter dem Monster, Tempo 0: es steht.
	monster.setup(def, {"prompt": GLYPHS, "prompt_alt": [GLYPHS]}, at.z + 1000.0, 0.0)
	monster.mastered = mastered
	monster.screen_sized_label = screen_sized
	monster.position = at
	parent.add_child(monster)
	monster.show_alts()
	return monster


## Ein Punkt im Bild der Kamera: `preferred`, wenn die Kamera ihn sieht, sonst 8 m vor ihr
## (Ich-Sicht).
static func point_in_view(camera: Camera3D, preferred: Vector3) -> Vector3:
	if camera == null or camera.is_position_in_frustum(preferred):
		return preferred
	return camera.global_position - camera.global_basis.z * 8.0
