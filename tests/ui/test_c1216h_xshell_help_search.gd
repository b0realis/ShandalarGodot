extends GutTest
## THE HELP'S SEARCH, THREE ROUGH EDGES (bug campaign 2026-12-16, hshell-1,
## -2 and -3; [method HelpPages.search], [HelpScreen]).
##
## 1. A query with an apostrophe or an accent ("Ring of Ma'rûf", "maruf",
##    "Don't auto tap") found the right page, but the line under it was
##    another paragraph: the search matched the folded words, the line
##    looked for them in the text as written.
## 2. A page's own title typed whole did not always put that page first
##    ("Combat" opened "Icons — the Combat Bar", "The Duel" "The Dueling
##    Table"), though the Contents says Enter opens the first.
## 3. Ctrl+F reached the search line only where Ctrl is the command key: on
##    a Mac it read Cmd alone, unlike every other Ctrl shortcut of the game.

var screen: HelpScreen


func before_each() -> void:
	screen = load("res://game/help/help_screen.tscn").instantiate()
	add_child_autofree(screen)
	await get_tree().process_frame


func _first(query: String) -> Dictionary:
	var found := HelpPages.search(HelpPages.search_index(HelpPages.pages()), query)
	assert_false(found.is_empty(), "\"%s\" finds a page" % query)
	return found[0] if not found.is_empty() else {}


# --------------------------------------- 1. the line of an accented word --

func test_an_accent_or_an_apostrophe_shows_its_own_line() -> void:
	for query: String in ["Ring of Ma'rûf", "maruf", "Ring of Maruf", "ma’rûf"]:
		var first := _first(query)
		assert_string_contains(String(first.get("line", "")), "Ma'rûf",
			"\"%s\": the line tells of the Ring" % query)
	var tap := _first("Don't auto tap")
	assert_string_contains(String(tap.get("line", "")), "Don't auto tap",
		"the line says the words typed")
	var plain := _first("dont auto tap")
	assert_string_contains(String(plain.get("line", "")), "Don't auto tap", "typed without the apostrophe too")


func test_the_line_is_cut_round_the_written_word() -> void:
	var long := "A long paragraph about something else entirely, that goes on and on for many words before it comes to the card it is about, and on and on a while more: Ring of Ma'rûf, the card itself, and then goes on for quite a while after it too, so the line must be cut."
	var line := HelpPages._search_line([long], HelpPages.fold("maruf").strip_edges().split(" ", false))
	assert_string_contains(line, "Ma'rûf", "the cut keeps the word as written")
	assert_true(line.begins_with("…"), "cut before it")
	var accents := "Æ and æ, Straße and Œuvre, ß and ß and ß, æ œ æ œ æ œ æ œ: every one of them widens as it folds, so the folded letters run ahead of the written ones by the word: Ma'rûf, and the rest."
	assert_string_contains(HelpPages._search_line([accents], PackedStringArray(["maruf"])), "Ma'rûf",
		"a widened letter before it does not shift the cut")


func test_a_word_inside_another_does_not_choose_the_line() -> void:
	var line := HelpPages._search_line(["It untaps at once.", "Tap it for mana."], PackedStringArray(["tap"]))
	assert_eq(line, "Tap it for mana.", "the search takes the start of a word, and so does its line")


func test_the_mapped_fold_is_the_fold() -> void:
	for text: String in ["Ring of Ma'rûf!", "First-strike, (Trample)", "  Æther — Don’t  stop…", "", "'", "ß"]:
		var mapped: Variant = (HelpPages as Script).call("_fold_mapped", text)
		assert_true(mapped is Array, "the fold with its map")
		if mapped is Array:
			assert_eq(String(mapped[0]), HelpPages.fold(text), "\"%s\"" % text)


func test_the_index_keeps_each_texts_fold_and_the_pages_words() -> void:
	for entry: Dictionary in HelpPages.search_index(HelpPages.pages()):
		var written: Array = entry["written"]
		assert_eq(String(entry["key"]), HelpPages.fold(" ".join(written)), "%s: the page's words" % entry["title"])
		var keys: Array = entry.get("keys", [])
		assert_eq(keys.size(), written.size())
		for i in mini(keys.size(), written.size()):
			if String(keys[i]) != HelpPages.fold(String(written[i])):
				assert_eq(String(keys[i]), HelpPages.fold(String(written[i])), "%s: text %d" % [entry["title"], i])
				break


# ------------------------------------------------ 2. a page's own title --

func test_a_pages_own_title_comes_first() -> void:
	var pages := HelpPages.pages()
	var index := HelpPages.search_index(pages)
	for i in range(1, pages.size()):
		var title := String(pages[i].title)
		var found := HelpPages.search(index, title)
		assert_false(found.is_empty(), title)
		if not found.is_empty():
			assert_eq(String(found[0]["title"]), title, "\"%s\" typed whole: its page first" % title)
	assert_eq(String(_first("combat")["title"]), "Combat")
	assert_eq(String(_first("the duel")["title"]), "The Duel")


func test_enter_on_a_title_opens_that_page() -> void:
	var pages := HelpPages.pages()
	var combat := -1
	for i in pages.size():
		if String(pages[i].title) == "Combat":
			combat = i
	assert_gt(combat, 0)
	screen._on_search_submitted("Combat")
	assert_eq(screen.current_page(), combat)


# ---------------------------------------------------------- 3. Ctrl+F --

func _press_f(ctrl: bool, meta: bool) -> void:
	var key := InputEventKey.new()
	key.keycode = KEY_F
	key.ctrl_pressed = ctrl
	key.meta_pressed = meta
	key.pressed = true
	screen._input(key)


func test_ctrl_f_and_cmd_f_go_to_the_line_on_every_system() -> void:
	_press_f(true, false)
	assert_true(screen._search.has_focus(), "Ctrl+F, as every Ctrl shortcut of the game")
	screen._search.release_focus()
	_press_f(false, true)
	assert_true(screen._search.has_focus(), "Cmd+F (Meta), a Mac's own habit")
	screen._search.release_focus()
	_press_f(false, false)
	assert_false(screen._search.has_focus(), "a bare F is the pages'")
