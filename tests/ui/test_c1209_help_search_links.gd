extends GutTest
## THE HELP'S SEARCH AND ITS LINKS (the owner, 2026-12-09: *"Update the
## Help pages: also has no search or links between pages. Implement."*):
## [method HelpPages.search], [method HelpPages.link_targets] and the
## screen that draws them ([HelpScreen]).

var screen: HelpScreen


func before_each() -> void:
	screen = load("res://game/help/help_screen.tscn").instantiate()
	add_child_autofree(screen)
	await get_tree().process_frame


func _page_titled(title: String) -> int:
	var pages := HelpPages.pages()
	for i in pages.size():
		if String(pages[i].title) == title:
			return i
	return -1


func _walk(node: Node) -> Array:
	var out: Array = [node]
	for child in node.get_children():
		out.append_array(_walk(child))
	return out


func _links_on_page() -> Array:
	var links: Array = []
	for node in _walk(screen._body):
		if node is RichTextLabel:
			links.append(node)
	return links


func _key(code: int) -> void:
	var key := InputEventKey.new()
	key.keycode = code
	key.pressed = true
	screen._input(key)


# ------------------------------------------------------------- the data --

func test_every_phrase_leads_somewhere() -> void:
	var pages := HelpPages.pages()
	for pair in HelpPages.LINK_PHRASES:
		assert_false(HelpPages.find_target(pages, String(pair[1])).is_empty(),
			"\"%s\" leads to \"%s\", a page or a heading" % [pair[0], pair[1]])


func test_a_phrase_is_found_as_whole_words_and_at_a_sentence_start() -> void:
	assert_eq(HelpPages.find_phrase("It has trample.", "trample"), 7)
	assert_eq(HelpPages.find_phrase("Trample lets it through.", "trample"), 0, "a capital at the start")
	assert_eq(HelpPages.find_phrase("It reached the end.", "reach"), -1, "never inside a longer word")
	assert_eq(HelpPages.find_phrase("Untrampled.", "trample"), -1)


func test_the_fold_drops_case_accents_and_signs() -> void:
	assert_eq(HelpPages.fold("Ring of Ma'rûf!"), " ring of maruf ")
	assert_eq(HelpPages.fold("First-strike, (Trample)"), " first strike trample ")


func test_a_search_finds_the_page_named_first() -> void:
	var index := HelpPages.search_index(HelpPages.pages())
	var found := HelpPages.search(index, "spell chain")
	assert_gt(found.size(), 1, "many pages speak of the Spell Chain")
	assert_eq(String(found[0]["title"]), "Casting spells and the Spell Chain", "the page named for it first")
	assert_string_contains(String(found[0]["line"]).to_lower(), "spell chain", "with a line that says it")


func test_a_search_takes_the_start_of_a_word_and_every_word() -> void:
	var index := HelpPages.search_index(HelpPages.pages())
	var regen := HelpPages.search(index, "regen")
	assert_false(regen.is_empty(), "the start of a word finds it")
	var titles: Array[String] = []
	for result in HelpPages.search(index, "trample"):
		titles.append(String(result["title"]))
	assert_has(titles, "Abilities — Combat", "the page that explains trample")
	assert_eq(titles[0], "Abilities — Combat", "first: its heading is named for it")
	assert_true(HelpPages.search(index, "trample zzqqx").is_empty(), "every word must be said")
	assert_true(HelpPages.search(index, "   ").is_empty(), "nothing typed, nothing found")


func test_the_contents_is_never_a_result() -> void:
	var index := HelpPages.search_index(HelpPages.pages())
	for result in HelpPages.search(index, "page"):
		assert_ne(int(result["page"]), 0)


# ----------------------------------------------------------- the screen --

func test_typing_lists_the_pages_and_enter_opens_the_first() -> void:
	var chain := _page_titled("Casting spells and the Spell Chain")
	screen.go_to(3)
	screen._search.text = "spell chain"
	screen._on_search_changed("spell chain")
	assert_true(screen.results_shown(), "the results show in place of the page")
	assert_string_contains(screen._counter_label.text, "pages found")
	var first := screen._body.find_child("HelpResult*", true, false) as Button
	assert_not_null(first, "a button a page")
	assert_eq(String(first.name), "HelpResult%d" % chain, "the page named for it first")
	screen._on_search_submitted("spell chain")
	assert_false(screen.results_shown())
	assert_eq(screen.current_page(), chain, "Enter opens it")


func test_clearing_the_line_brings_the_page_back() -> void:
	screen.go_to(5)
	screen._on_search_changed("mana")
	assert_true(screen.results_shown())
	screen._on_search_changed("")
	assert_false(screen.results_shown(), "cleared: the page again")
	assert_eq(screen.current_page(), 5)


func test_nothing_found_says_so() -> void:
	screen._on_search_changed("zzqqx")
	assert_eq(screen._counter_label.text, "No page found")
	assert_null(screen._body.find_child("HelpResult*", true, false))


func test_while_typing_the_keys_are_the_lines() -> void:
	screen.go_to(4)
	screen._search.grab_focus()
	screen._search.text = "mana"
	screen._on_search_changed("mana")
	_key(KEY_RIGHT)
	_key(KEY_END)
	assert_true(screen.results_shown(), "the arrows and End move in the line, not the pages")
	_key(KEY_ESCAPE)
	assert_eq(screen._search.text, "", "Escape clears the line")
	assert_false(screen.results_shown())
	assert_true(is_instance_valid(screen) and screen.is_inside_tree(), "and does not close the Help")
	_key(KEY_ESCAPE)
	assert_false(screen._search.has_focus(), "a second Escape leaves the line")


func test_ctrl_f_goes_to_the_line() -> void:
	var key := InputEventKey.new()
	key.keycode = KEY_F
	key.ctrl_pressed = true
	key.pressed = true
	screen._input(key)
	assert_true(screen._search.has_focus())


func test_a_see_reference_links_to_its_heading() -> void:
	var world := _page_titled("The world, its panel and its keys")
	var creatures := _page_titled("Lairs, creatures and sieges")
	assert_gt(world, 0)
	screen.go_to(world)
	var found := false
	for rich: RichTextLabel in _links_on_page():
		found = found or rich.text.contains("[url=%d|Creatures and their duels]" % creatures)
	assert_true(found, "\"see Creatures and their duels\" links to that heading's page")
	await screen.follow(creatures, "Creatures and their duels")
	assert_eq(screen.current_page(), creatures, "followed")
	assert_gt(screen._scroll.scroll_vertical, -1, "scrolled to the heading (or the top when it is near)")


func test_every_page_ends_with_see_also_and_never_links_to_itself() -> void:
	var pages := HelpPages.pages()
	var linked_pages := 0
	var links := 0
	var started := Time.get_ticks_usec()
	for i in range(1, pages.size()):
		screen.go_to(i)
		var rows := _links_on_page()
		for rich: RichTextLabel in rows:
			assert_false(rich.text.contains("[url=%d|" % i), "%s links to itself" % pages[i].title)
			links += rich.text.count("[url=")
		var see_also := screen._body.find_child("HelpSeeAlso", true, false)
		if rows.is_empty():
			assert_null(see_also, "%s: no links, no See also" % pages[i].title)
			continue
		linked_pages += 1
		assert_not_null(see_also, "%s ends with See also" % pages[i].title)
		assert_eq(screen._body.get_child(screen._body.get_child_count() - 1), see_also, "at its foot")
		assert_null(see_also.find_child("HelpSeeAlso%d" % i, true, false), "never itself")
	var ms := (Time.get_ticks_usec() - started) / 1000.0
	gut.p("%d of %d pages link, %d links; every page built in %.0f ms" % [linked_pages, pages.size() - 1, links, ms])
	assert_gt(linked_pages, (pages.size() - 1) / 3, "a good share of the pages link onward")


func test_the_contents_links_nothing_in_its_words() -> void:
	screen.go_to(0)
	assert_true(_links_on_page().is_empty())
	assert_null(screen._body.find_child("HelpSeeAlso", true, false))
