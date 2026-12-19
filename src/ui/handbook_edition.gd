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

## Auf eigener Zeile nimmt ein Kommentar seinen Zeilenumbruch mit, in der Zeile nicht.
static var _without_line := RegEx.create_from_string(
		"(?m)^<!--\\s*ohne (\\w+)\\s*-->\\n([\\s\\S]*?)^<!--\\s*/ohne \\1\\s*-->\\n")
static var _without := RegEx.create_from_string(
		"<!--\\s*ohne (\\w+)\\s*-->([\\s\\S]*?)<!--\\s*/ohne \\1\\s*-->")
static var _only_line := RegEx.create_from_string(
		"(?m)^<!--\\s*nur (\\w+):\\s*([\\s\\S]*?)\\s*-->\\n")
static var _only := RegEx.create_from_string("<!--\\s*nur (\\w+):\\s*([\\s\\S]*?)\\s*-->")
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
	out = _replace(out, _without_line,
			func(m: RegExMatch): return "" if m.get_string(1) == edition else m.get_string(2))
	out = _replace(out, _without,
			func(m: RegExMatch): return "" if m.get_string(1) == edition else m.get_string(2))
	out = _replace(out, _only_line,
			func(m: RegExMatch): return m.get_string(2) + "\n" if m.get_string(1) == edition else "")
	return _replace(out, _only,
			func(m: RegExMatch): return m.get_string(2) if m.get_string(1) == edition else "")


## Jeder Treffer von `pattern` wird durch `with.call(treffer)` ersetzt.
static func _replace(text: String, pattern: RegEx, with: Callable) -> String:
	var out := ""
	var at := 0
	for m in pattern.search_all(text):
		out += text.substr(at, m.get_start() - at) + str(with.call(m))
		at = m.get_end()
	return out + text.substr(at)


## „[Kapitel 18](datei.md)“ bekommt die Nummer der Fassung, oder den Titel, wenn die Fassung
## das Kapitel nicht hat.
static func _renumber(markdown: String, numbers: Dictionary, titles: Dictionary) -> String:
	return _replace(markdown, _reference, func(m: RegExMatch) -> String:
		var target := m.get_string(2)
		var text := "Kapitel %d%s" % [int(numbers[target]), m.get_string(1)] \
				if numbers.has(target) else "„%s“" % str(titles.get(target, target))
		return "[%s](%s%s)" % [text, target, m.get_string(3)])
