extends GutTest
## A LONG LIST'S SEARCH LINE TAKES A PASTE (the robustness campaign of
## 2026-12-16, rshell-1). The line a one-pick question of more than forty
## lines takes (Ring of Ma'rûf's ~900 names, a library search) folded the
## typed text again for every line at every change, and had no length: a
## pasted deck list froze the screen a second a key, sixteen thousand
## letters fourteen seconds. Pinned: the typed text is folded once a
## change, the line holds at most [constant Handicaps.NAME_MOST] letters
## (the longest name the game knows), and the lines kept are the same.

var t: DuelScreen


func before_each() -> void:
	var p := DuelPosition.new()
	p.add(0, DuelPosition.TABLE, "Forest")
	p.add(1, DuelPosition.TABLE, "Mountain")
	p.active_player = 0
	p.step = Mtg.Step.MAIN1
	var base := DuelConfig.hotseat_default()
	base.pilots = [null, AiProfile.wizard()]
	base.pace = 1000.0
	base.rng_seed = 7
	var config := base.for_test(p, 7)
	config.pace = 1000.0
	t = load("res://game/duel/duel_screen.tscn").instantiate()
	t.config = config
	t.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child_autofree(t)
	for i in 3:
		await get_tree().process_frame


## The Ring's pick: every name of the 1997 game, one line each.
func _long_question() -> LineEdit:
	var choice := PlayerChoice.new(PlayerChoice.Kind.OPTION, 0, "Choose a card")
	var names: Array[String] = []
	for n in CardRegistry.original_names():
		names.append(String(n))
	choice.options = names
	assert_true(DuelScreen.choice_searchable(choice), "control: the list takes the search line")
	t._build_choice_overlay(choice)
	return t._choice_overlay.find_child("ChoiceSearch", true, false)


func _shown() -> Array[String]:
	var out: Array[String] = []
	for line in t._choice_overlay.find_children("*", "BaseButton", true, false):
		if (line as Control).has_meta(DuelScreen.CHOICE_INDEX_META) and (line as Control).visible:
			out.append((line as Button).text)
	return out


func test_the_search_line_holds_the_longest_name_and_no_more() -> void:
	var search := _long_question()
	await get_tree().process_frame
	assert_not_null(search)
	if search == null:
		return
	assert_eq(search.max_length, Handicaps.NAME_MOST, "capped at the longest name the game knows")
	search.insert_text_at_caret("x".repeat(5000))
	assert_eq(search.text.length(), Handicaps.NAME_MOST, "a paste is cut at the cap")
	t._close_choice_overlay()


func test_a_huge_text_filters_the_list_at_once() -> void:
	var search := _long_question()
	await get_tree().process_frame
	if search == null:
		fail_test("no search line")
		return
	# What the line would say about a paste were it not capped: the filter
	# itself is bounded by the list, not by the list times the text.
	var typed := "Lightning Bolt ".repeat(1100)   # 16,500 letters
	var started := Time.get_ticks_msec()
	search.text_changed.emit(typed)
	var spent := Time.get_ticks_msec() - started
	gut.p("16,500 letters over %d lines: %d ms" % [CardRegistry.original_names().size(), spent])
	assert_lt(spent, 1500, "one fold, then the lines (it took fourteen seconds)")
	assert_eq(_shown(), [] as Array[String], "nothing answers to it")
	t._close_choice_overlay()


func test_the_lines_kept_are_the_same() -> void:
	var search := _long_question()
	await get_tree().process_frame
	# The long list comes in over frames (the smoothness campaign of
	# 2026-12-16, sduel-1): the lines are compared once they are all in.
	for _i in 300:
		if not t.choice_lines_coming():
			break
		await get_tree().process_frame
	if search == null:
		fail_test("no search line")
		return
	for typed in ["lotus", "MARUF", "of ma", "  ", "Bolt", "zzzq"]:
		search.text_changed.emit(typed)
		var want: Array[String] = []
		var names := CardRegistry.original_names()
		for i in names.size():
			if DuelScreen.choice_line_matches(CardRegistry.name_key(String(names[i])), typed):
				want.append(String(names[i]))
		var got: Array[String] = []
		for text in _shown():
			# "1. Name" on the first nine lines, the name itself after.
			var dot := text.find(". ")
			got.append(text.substr(dot + 2) if dot >= 0 and dot <= 2 else text)
		assert_eq(got, want, "'%s' keeps the lines it kept" % typed)
	t._close_choice_overlay()
