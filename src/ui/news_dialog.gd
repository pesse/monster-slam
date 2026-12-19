class_name NewsDialog
extends Control
## Overlay „Neuigkeiten“: die letzten Releases aus `ReleaseNews`, je Fassung ein Abschnitt
## aus news_entry.tscn, die seit `seen` neuen markiert. Öffnet nur über `open()`.

const ENTRY_SCENE := preload("res://scenes/ui/news_entry.tscn")

signal closed()

@onready var _entries: VBoxContainer = %Entries
@onready var _empty: Label = %Empty
@onready var _footer: RichTextLabel = %Footer


func _ready() -> void:
	hide()
	(%CloseButton as Button).pressed.connect(_close)
	_footer.meta_clicked.connect(func(url): OS.shell_open(str(url)))
	# Die Release-Seite trägt auch die Neuerungen, die die Browser-Fassung nicht betreffen.
	_footer.visible = not OS.has_feature("web")


func _input(event: InputEvent) -> void:
	if visible and event.is_action_pressed("ui_cancel"):
		_close()
		accept_event()


## Zeigt `entries` (neuester zuerst); neuer als `seen` heißt markiert.
func open(entries: Array[Dictionary], seen: String) -> void:
	for child in _entries.get_children():
		if child != _empty:
			_entries.remove_child(child)
			child.queue_free()
	_empty.visible = entries.is_empty()
	for entry in entries:
		var node := ENTRY_SCENE.instantiate()
		_entries.add_child(node)
		(node.get_node("%Version") as Label).text = "Version %s" % entry["version"]
		(node.get_node("%NewMark") as Label).visible = ReleaseNews.is_new(entry, seen)
		(node.get_node("%Date") as Label).text = ReleaseNews.date_label(str(entry.get("pub_date", "")))
		(node.get_node("%Notes") as RichTextLabel).text = \
				MarkdownToBbcode.convert(str(entry.get("notes", "")))
	(%Scroll as ScrollContainer).scroll_vertical = 0
	show()
	(%CloseButton as Button).grab_focus()


func _close() -> void:
	hide()
	closed.emit()
