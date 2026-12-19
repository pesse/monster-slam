extends GdUnitTestSuite
## Eine Fassung des Handbuchs entsteht aus denselben Kapiteln: Kommentare wählen Stellen aus,
## Titel und Verweise bekommen die Nummern der Fassung.

const MD := "# 18. Lernen\n\nVorne.\n<!-- ohne istqb -->\nNur Vokabeln.\n<!-- /ohne istqb -->\n" \
		+ "<!-- nur istqb: Nur Begriffe,\nüber zwei Zeilen. -->\nSiehe [Kapitel 25](25-w.md#a), " \
		+ "[Kapitel 5: Kampf](05-k.md) und [Kapitel 18](18-l.md).\n"
const NUMBERS := {"18-l.md": 3, "25-w.md": 1}
const TITLES := {"05-k.md": "Der Kampf"}


func test_the_whole_handbook_keeps_its_numbers_and_drops_the_other_edition() -> void:
	var page := HandbookEdition.page(MD, "18-l.md", "", NUMBERS, TITLES)
	assert_str(page).starts_with("# 18. Lernen")
	assert_str(page).contains("Nur Vokabeln.")
	assert_str(page).not_contains("Nur Begriffe")
	assert_str(page).not_contains("<!--")
	assert_str(page).contains("[Kapitel 25](25-w.md#a)")


func test_the_istqb_edition_renumbers_and_picks_its_passages() -> void:
	var page := HandbookEdition.page(MD, "18-l.md", HandbookEdition.ISTQB, NUMBERS, TITLES)
	assert_str(page).starts_with("# 3. Lernen")
	assert_str(page).not_contains("Nur Vokabeln.")
	assert_str(page).contains("Nur Begriffe,\nüber zwei Zeilen.")
	assert_str(page).not_contains("<!--")
	assert_str(page).contains("[Kapitel 1](25-w.md#a)")
	assert_str(page).contains("[„Der Kampf“](05-k.md)")
	assert_str(page).contains("[Kapitel 3](18-l.md)")


func test_a_chapter_outside_the_edition_loses_its_number() -> void:
	var page := HandbookEdition.page(MD, "05-k.md", HandbookEdition.ISTQB, NUMBERS, TITLES)
	assert_str(page).starts_with("# Lernen")


## Kein Kapitel steht in der ISTQB-Fassung mit einem Verweis, der ins Leere zeigt oder eine
## Nummer des ganzen Handbuchs behält.
func test_every_istqb_page_has_only_its_own_numbers() -> void:
	Handbook.istqb = true
	var chapters := Handbook.chapters()
	var pages := {}
	for chapter in chapters:
		pages[chapter.file] = Handbook.page(chapter.file)
	Handbook.istqb = false
	var reference := RegEx.create_from_string("\\[Kapitel (\\d+)[^\\]]*\\]\\(([^)#]+)")
	for file: String in pages:
		for m in reference.search_all(pages[file]):
			var at := chapters.map(func(c): return c.file).find(m.get_string(2))
			assert_int(at).override_failure_message("%s: %s" % [file, m.get_string()]) \
					.is_equal(int(m.get_string(1)))


## Ein Kommentar auf eigener Zeile verschwindet mit ihr, einer in der Zeile lässt sie stehen.
func test_comments_inside_a_line_keep_its_breaks() -> void:
	var md := "- eins,<!-- ohne istqb --> zwei,<!-- /ohne istqb -->\n  drei\n" \
			+ "<!-- nur istqb: - vier -->\n- fünf\n"
	assert_str(HandbookEdition.page(md, "x.md", "", {}, {})) \
			.is_equal("- eins, zwei,\n  drei\n- fünf\n")
	assert_str(HandbookEdition.page(md, "x.md", HandbookEdition.ISTQB, {}, {})) \
			.is_equal("- eins,\n  drei\n- vier\n- fünf\n")
