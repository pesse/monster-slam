class_name XpPopup
extends Label3D
## Das „+N XP“ an der Trefferstelle, in der Farbe des Erfahrungsrings der Kopfleiste. Nach
## dem Einhängen lässt `rise` es aufpoppen, steigen und ausblenden; danach gibt es sich frei.
## Ohne `rise` steht es still (FxWarmup).

## Bildgröße in der Ich-Sicht (Label3D.fixed_size, Anteil der Bildhöhe je Schriftpixel).
const SCREEN_PIXEL_SIZE := 0.000576
## Wie hoch es steigt (m) und wie lange (s).
const RISE := 4.0
const RISE_TIME := 1.2


func _init(shown_text: String) -> void:
	text = shown_text
	font_size = 200
	pixel_size = 0.02
	billboard = BaseMaterial3D.BILLBOARD_ENABLED
	no_depth_test = true
	modulate = Color(1.0, 0.9, 0.25)
	outline_size = 32
	outline_modulate = Color(0.15, 0.08, 0.0, 1.0)


static func of(amount: int) -> XpPopup:
	return XpPopup.new("+%d XP" % amount)


## Feste Bildgröße für die Ich-Sicht, sonst füllte der Text aus der Nähe das Bild.
func fix_on_screen() -> void:
	fixed_size = true
	pixel_size = SCREEN_PIXEL_SIZE


func rise(height := RISE) -> void:
	scale = Vector3.ONE * 0.4
	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(self, "scale", Vector3.ONE * 1.15, 0.22) \
			.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(self, "position:y", position.y + height, RISE_TIME) \
			.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(self, "modulate:a", 0.0, 0.5).set_delay(0.7)
	tw.chain().tween_callback(queue_free)
