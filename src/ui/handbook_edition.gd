class_name HandbookEdition
extends RefCounted
## Eine Fassung des Handbuchs aus denselben Kapiteln: ihre Startseite wählt und ordnet sie,
## `page` zählt Titel und Verweise danach neu und löst die Fassungs-Kommentare auf.
##
## Im Markdown, auf GitHub unsichtbar:
## - `<!-- nur istqb: Text -->` steht nur in dieser Fassung, auch über mehrere Absätze.
## - `<!-- ohne istqb -->` … `<!-- /ohne istqb -->` fehlt in dieser Fassung.

## Kennung der ISTQB-Fassung in den Kommentaren.
const ISTQB := "istqb"

static var _only := RegEx.create_from_string("<!--\\s*nur (\\w+):\\s*([\\s\\S]*?)\\s*-->")
static var _without := RegEx.create_from_string(
		"<!--\\s*ohne (\\w+)\\s*-->[\\s\\S]*?<!--\\s*/ohne \\1\\s*-->\\n?")
static var _marker := RegEx.create_from_string("<!--\\s*/?ohne \\w+\\s*-->\\n?")
static var _title := RegEx.create_from_string("^(#\\s+)\\d+\\.\\s+")
static var _reference := RegEx.create_from_string(
		"\\[Kapitel \\d+(: [^\\]]+)?\\]\\(([^)#]+\\.md)(#[^)]*)?\\)")


## Ein Kapitel in der Fassung `edition` ("" ist das ganze Handbuch). `numbers`: Datei ->
## Nummer in dieser Fassung; `titles`: Datei -> Titel aus dem ganzen Handbuch, für Verweise
## auf Kapitel, die die Fassung nicht hat.
static func page(markdown: String, file: String, edition: String, numbers: Dictionary,
		titles: Dictionary) -> String:
	var out := _resolve_comments(markdown, edition)
	if edition == "":
		return out
	var lines := out.split("\n")
	for i in lines.size():
		if _title.search(lines[i]) != null:
			var prefix := "%d. " % int(numbers[file]) if numbers.has(file) else ""
			lines[i] = _title.sub(lines[i], "${1}" + prefix)
			break
	return _renumber("\n".join(lines), numbers, titles)


static func _resolve_comments(markdown: String, edition: String) -> String:
	var out := markdown
	for m in _without.search_all(markdown):
		if m.get_string(1) == edition:
			out = out.replace(m.get_string(), "")
	for m in _only.search_all(out):
		out = out.replace(m.get_string(), m.get_string(2) if m.get_string(1) == edition else "")
	return _marker.sub(out, "", true)


## „[Kapitel 18](datei.md)“ bekommt die Nummer der Fassung, oder den Titel, wenn die Fassung
## das Kapitel nicht hat.
static func _renumber(markdown: String, numbers: Dictionary, titles: Dictionary) -> String:
	var out := ""
	var at := 0
	for m in _reference.search_all(markdown):
		var target := m.get_string(2)
		var text := "Kapitel %d%s" % [int(numbers[target]), m.get_string(1)] \
				if numbers.has(target) else "„%s“" % str(titles.get(target, target))
		out += markdown.substr(at, m.get_start() - at)
		out += "[%s](%s%s)" % [text, target, m.get_string(3)]
		at = m.get_end()
	return out + markdown.substr(at)
