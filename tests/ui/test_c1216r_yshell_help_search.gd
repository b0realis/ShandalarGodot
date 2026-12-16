extends GutTest
## THE HELP'S SEARCH COUNTS EACH WORD ONCE (robustness campaign 2026-12-16,
## rshell-4). [method HelpPages.search] walked every word of the query over
## every page, a repeated word as often as it was repeated: a paste that
## repeats a word every page holds ("the the the …", a log line) cost a
## pass of every page per repeat — 32,000 letters 4.6 s, at every key typed
## after it. Now each distinct word is walked once and its repeats counted
## by number, so the pages found, their order and their scores are exactly
## what they were.

var _index: Array = []


func before_all() -> void:
	_index = HelpPages.search_index(HelpPages.pages())


## The search as it scored before the fix: every word of the query, its
## repeats included, walked over the page (a copy of the old loop).
func _old_scores(query: String) -> Dictionary:
	var words := HelpPages.fold(query).strip_edges().split(" ", false)
	var whole := " " + " ".join(words)
	var scores := {}
	for entry: Dictionary in _index:
		var title_key := String(entry["title_key"])
		var heads_key := String(entry.get("heads_key", ""))
		var key := String(entry["key"])
		var score := 0
		var all := true
		for word in words:
			var in_title := title_key.contains(" " + word)
			var count := mini(key.count(" " + word), 10)
			if not in_title and count == 0:
				all = false
				break
			score += (20 if in_title else (12 if heads_key.contains(" " + word) else 0)) + count
		if not all:
			continue
		if title_key.contains(whole):
			score += 100
			if title_key == whole + " ":
				score += 100
		elif key.contains(whole):
			score += 10
		scores[int(entry["page"])] = score
	return scores


func test_a_query_with_repeated_words_finds_and_orders_as_before() -> void:
	for query: String in ["the the", "card the card", "tap tap tap mana", "Combat combat", "the card",
			"mana mana mana mana", "Ring of Ma'rûf of", "deck deck builder deck"]:
		var found := HelpPages.search(_index, query)
		var old := _old_scores(query)
		assert_eq(found.size(), old.size(), "\"%s\": the same pages" % query)
		var lines_seen := 0
		for result: Dictionary in found:
			assert_eq(int(result["score"]), int(old.get(int(result["page"]), -1)),
				"\"%s\": page %d scores as before" % [query, int(result["page"])])
			if String(result["line"]) != "":
				lines_seen += 1
		assert_eq(lines_seen, found.size(), "\"%s\": each found page has its line" % query)
		for i in range(1, found.size()):
			var a: Dictionary = found[i - 1]
			var b: Dictionary = found[i]
			assert_true(int(a["score"]) > int(b["score"]) or (int(a["score"]) == int(b["score"])
				and int(a["page"]) < int(b["page"])), "\"%s\": best first, then reading order" % query)


func test_the_line_under_a_page_is_the_one_the_whole_query_chose() -> void:
	var by_page := {}
	for entry: Dictionary in _index:
		by_page[int(entry["page"])] = entry
	for query: String in ["tap tap", "mana the mana", "maruf maruf", "the card the card", "deck deck builder"]:
		# The line as it was chosen before the fix: from every word typed.
		var words := HelpPages.fold(query).strip_edges().split(" ", false)
		var found := HelpPages.search(_index, query)
		assert_gt(found.size(), 0, "control: \"%s\" finds pages" % query)
		for result: Dictionary in found:
			var entry: Dictionary = by_page[int(result["page"])]
			assert_eq(String(result["line"]),
				HelpPages._search_line(entry["written"], words, entry.get("keys", [])),
				"\"%s\": page %d's line as before" % [query, int(result["page"])])


func test_a_long_paste_of_one_common_word_answers_at_once() -> void:
	var parts := PackedStringArray()
	while parts.size() * 4 < 32000:
		parts.append("the")
	var query := " ".join(parts)
	var t0 := Time.get_ticks_usec()
	var found := HelpPages.search(_index, query)
	var ms := (Time.get_ticks_usec() - t0) / 1000.0
	gut.p("32,000 letters of \"the the …\": %d pages in %.1f ms" % [found.size(), ms])
	assert_eq(found.size(), HelpPages.search(_index, "the").size(), "the pages \"the\" finds")
	# 4.6 s before the fix on the owner's desk; a pass of one word now.
	assert_lt(ms, 400.0, "one pass, not one a repeat")
