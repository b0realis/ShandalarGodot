extends GutTest
## THE HELP, SMOOTHER (smoothness campaign 2026-12-16, sshell-3, -5, -7):
## the link table made in one walk over the pages and the search's index
## kept between openings; a link to a heading shows its page at the
## heading, not its top first; the results of a search come back after one
## of them was opened.

var screen: HelpScreen


func before_each() -> void:
	screen = load("res://game/help/help_screen.tscn").instantiate()
	add_child_autofree(screen)
	await get_tree().process_frame


## The pages a turn let go are freed at the frame's end.
func after_each() -> void:
	await get_tree().process_frame


func _ms(t0: int) -> float:
	return (Time.get_ticks_usec() - t0) / 1000.0


## The table as it was made before (each name looked for over every page).
static func _table_as_before(pages: Array) -> Array:
	var links: Array = []
	var seen := {}
	var add := func(phrase: String, target: Dictionary, at: int) -> void:
		if target.is_empty() or seen.has(phrase):
			return
		seen[phrase] = true
		links.append({"phrase": phrase, "page": int(target["page"]),
			"anchor": String(target["anchor"]), "at": at})
	for i in range(1, pages.size()):
		var title := String(pages[i].get("title", ""))
		add.call(title, {"page": i, "anchor": ""}, 0)
		add.call("see " + title, {"page": i, "anchor": ""}, 4)
	for i in range(1, pages.size()):
		for block: Dictionary in pages[i].get("blocks", []):
			if String(block.get("kind", "")) == HelpPages.HEADING:
				var heading := String(block.get("text", ""))
				add.call("see " + heading, HelpPages.find_target(pages, heading), 4)
	for pair in HelpPages.LINK_PHRASES:
		add.call(String(pair[0]), HelpPages.find_target(pages, String(pair[1])), 0)
	links.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return String(a["phrase"]).length() > String(b["phrase"]).length())
	return links


# ------------------------------------------------- sshell-3: the openings --

func test_the_link_table_is_the_same_rows_in_the_same_order() -> void:
	var pages := HelpPages.pages()
	var table := HelpPages.link_targets(pages)
	assert_gt(table.size(), 400, "every title, heading and phrase")
	assert_eq(str(table), str(_table_as_before(pages)), "the same rows, in the same order")
	# Every answer of the one walk is find_target's.
	var places := HelpPages._link_places(pages)
	for name: String in ["Ironman", "Combat", "Phasing", "Help · Contents", "No such place"]:
		assert_eq(HelpPages._place_of(places, name), HelpPages.find_target(pages, name), name)


func test_the_link_table_is_made_in_one_walk() -> void:
	var pages := HelpPages.pages()
	var before := INF
	var now := INF
	for i in 3:
		var t0 := Time.get_ticks_usec()
		_table_as_before(pages)
		before = minf(before, _ms(t0))
		t0 = Time.get_ticks_usec()
		HelpPages.link_targets(pages)
		now = minf(now, _ms(t0))
	gut.p("link table: %.1f ms as before, %.1f ms now" % [before, now])
	assert_lt(now * 4.0, before, "a fraction of a walk a heading (%.1f against %.1f ms)" % [now, before])


func test_the_search_index_is_made_once_a_start() -> void:
	screen.search("mana")
	var first: Array = screen._index
	assert_false(first.is_empty())
	var again: HelpScreen = load("res://game/help/help_screen.tscn").instantiate()
	add_child_autofree(again)
	await get_tree().process_frame
	assert_eq(again.search("mana"), screen.search("mana"), "the same results")
	assert_true(is_same(again._index, first), "the second opening's first key made no index")
	# Pages that read differently (a key moved, a pack on) make it again.
	var changed: Array = HelpPages.pages()
	changed[1] = (changed[1] as Dictionary).duplicate(true)
	changed[1]["title"] = "A page renamed"
	var made: Array = HelpScreen._kept_index(changed)
	assert_false(is_same(made, first), "made again for other pages")
	assert_eq(str(made), str(HelpPages.search_index(changed)))
	# And the pages the screens read are the pages it is kept for again.
	assert_eq(str(HelpScreen._kept_index(HelpPages.pages())), str(HelpPages.search_index(HelpPages.pages())))


# -------------------------------------- sshell-5: a link to a heading --

func _a_heading_link() -> Dictionary:
	# A heading well down a long page, so its place is not the page's top.
	for link: Dictionary in HelpPages.link_targets(screen._pages):
		if String(link["anchor"]) == "Ironman":
			return link
	return {}


func test_a_link_to_a_heading_shows_the_page_at_the_heading() -> void:
	screen.slices = true
	var link := _a_heading_link()
	assert_false(link.is_empty(), "the Ironman heading is a link")
	screen.follow(int(link["page"]), String(link["anchor"]))
	var shown_at_top := 0
	for k in 2:
		await get_tree().process_frame
		if screen._body.modulate.a > 0.0 and screen._scroll.scroll_vertical == 0:
			shown_at_top += 1
	await get_tree().process_frame
	assert_eq(shown_at_top, 0, "no frame shows the page's top before the jump")
	assert_eq(screen.current_page(), int(link["page"]))
	assert_eq(screen._body.modulate.a, 1.0, "the page shows")
	var heading := screen._heading_label("Ironman")
	assert_not_null(heading)
	assert_gt(screen._scroll.scroll_vertical, 0, "scrolled down to it")
	assert_almost_eq(float(screen._scroll.scroll_vertical),
		heading.global_position.y - screen._body.global_position.y, 1.0, "at the heading")


func test_a_page_turned_meanwhile_is_shown_and_left_where_it_is() -> void:
	var link := _a_heading_link()
	screen.follow(int(link["page"]), String(link["anchor"]))
	await get_tree().process_frame
	screen.go_to(2)
	assert_eq(screen._body.modulate.a, 1.0, "the page turned to shows at once")
	await get_tree().process_frame
	await get_tree().process_frame
	assert_eq(screen.current_page(), 2)
	assert_eq(screen._scroll.scroll_vertical, 0, "the late link did not scroll the new page")
	assert_eq(screen._body.modulate.a, 1.0)


func test_a_heading_shown_without_scrolling_shows_at_once() -> void:
	# A heading that opens its page: nothing to scroll, nothing veiled.
	var pages := screen._pages
	var first_heading := {}
	for link: Dictionary in HelpPages.link_targets(pages):
		var blocks: Array = pages[int(link["page"])].get("blocks", [])
		if String(link["anchor"]) != "" and not blocks.is_empty() \
				and String(blocks[0].get("kind", "")) == HelpPages.HEADING \
				and String(blocks[0].get("text", "")) == String(link["anchor"]):
			first_heading = link
			break
	assert_false(first_heading.is_empty(), "some page opens with a heading a link names")
	if first_heading.is_empty():
		return
	screen.follow(int(first_heading["page"]), String(first_heading["anchor"]))
	assert_eq(screen._body.modulate.a, 1.0, "shown at once")
	await get_tree().process_frame
	await get_tree().process_frame
	await get_tree().process_frame
	assert_eq(screen._scroll.scroll_vertical, 0)
	assert_eq(screen._body.modulate.a, 1.0)


func test_a_link_to_a_page_shows_it_at_once() -> void:
	screen.follow(3)
	assert_eq(screen._body.modulate.a, 1.0, "no heading, no wait")
	assert_eq(screen.current_page(), 3)


# ----------------------------------------- sshell-7: the results back --

func _search_for(text: String) -> void:
	screen._search.grab_focus()
	screen._search.text = text
	screen._on_search_changed(text)


func test_enter_brings_the_results_back_after_one_was_opened() -> void:
	_search_for("mana")
	var found := screen.search("mana")
	assert_gt(found.size(), 3)
	var third := screen._body.find_child("HelpResult%d" % int(found[2]["page"]), true, false) as Button
	third.pressed.emit()
	assert_false(screen.results_shown())
	assert_eq(screen.current_page(), int(found[2]["page"]))
	screen._on_search_submitted(screen._search.text)
	assert_true(screen.results_shown(), "Enter: the list again")
	assert_eq(screen._counter_label.text, "%d pages found" % found.size())
	screen._on_search_submitted(screen._search.text)
	assert_false(screen.results_shown())
	assert_eq(screen.current_page(), int(found[0]["page"]), "Enter on the list: the first, as ever")


func test_down_and_a_click_into_the_line_bring_them_back_too() -> void:
	_search_for("combat damage")
	var found := screen.search("combat damage")
	(screen._body.find_child("HelpResult%d" % int(found[1]["page"]), true, false) as Button).pressed.emit()
	assert_false(screen.results_shown())
	screen._search.grab_focus()
	var down := InputEventKey.new()
	down.keycode = KEY_DOWN
	down.pressed = true
	assert_true(screen._search_key(down))
	assert_true(screen.results_shown(), "Down in the line: the list again")
	screen.go_to(4)
	screen._search.release_focus()
	screen._search.grab_focus()
	assert_true(screen.results_shown(), "a click into the line: the list again")
	assert_eq(screen._search.text, "combat damage", "the words kept")


func test_a_search_never_listed_still_opens_its_first_page_on_enter() -> void:
	var pages := HelpPages.pages()
	var combat := -1
	for i in pages.size():
		if String(pages[i].title) == "Combat":
			combat = i
	screen._on_search_submitted("Combat")
	assert_eq(screen.current_page(), combat, "nothing to bring back: Enter opens the first")
	assert_false(screen.results_shown())
	screen._search.text = ""
	screen._search.grab_focus()
	assert_false(screen.results_shown(), "an empty line brings nothing")
