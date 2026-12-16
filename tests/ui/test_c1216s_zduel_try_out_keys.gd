extends GutTest
## THE TRY OUT CARD WINDOW FOLDS EACH NAME ONCE (the smoothness campaign of
## 2026-12-16, sduel-4). Every key typed in `Put a card into play...` /
## `Put a card into the hand...` folded every name of the pool again
## ([method CardRegistry.name_key], a letter at a time) before it listed the
## rows: 11–26 ms a key with the ten packs on. A name is now folded the first
## time the window looks at it and kept while the window is open, as the
## Test hands picker keeps its own. Pinned: the rows each key lists are the
## ones the plain fold lists, in order, greyed and noted the same, and the
## window keeps one fold of each name for all its keys.

var screen: DuelScreen


func after_each() -> void:
	ThinkGate.join()
	ThinkGate.drop()


func _table() -> void:
	screen = load("res://game/duel/duel_screen.tscn").instantiate()
	add_child_autofree(screen)
	await get_tree().process_frame
	var g := screen.game
	g.active_player = 0
	g._enter_step(Mtg.STEP_ORDER.find(Mtg.Step.MAIN1))
	g.priority_player = 0
	screen.mode = DuelScreen.Mode.NORMAL
	screen._refresh()


## The rows the window lists for [param typed], by the plain fold of every
## name — the window's rule before the cache.
func _expected(typed: String, into_play: bool) -> Array:
	var out: Array = []
	var wanted := CardRegistry.name_key(typed)
	for value in CardRegistry.all_names():
		var card_name := String(value)
		if wanted != "" and not CardRegistry.name_key(card_name).contains(wanted):
			continue
		if into_play and not CardRegistry.get_card(card_name).is_permanent_type():
			continue
		if out.size() >= DuelTryMenu.PICKER_ROWS:
			out.append("… more: type more of the name")
			break
		out.append(card_name)
	return out


func _rows(list: ItemList) -> Array:
	var out: Array = []
	for i in list.item_count:
		out.append(list.get_item_text(i))
	return out


func test_every_key_lists_what_the_plain_fold_lists() -> void:
	await _table()
	for into_play in [false, true]:
		screen.try_out().open_picker(0, into_play)
		var dialog: Node = screen.find_child(DuelTryMenu.WINDOW, true, false)
		var search: LineEdit = dialog.find_child("TryOutSearch", true, false)
		var list: ItemList = dialog.find_child("TryOutList", true, false)
		assert_eq(_rows(list), _expected("", into_play), "the opening list")
		var folded: Variant = dialog.get_meta(DuelTryMenu.FOLDED_META, null)
		assert_true(folded is Dictionary, "the window keeps its folds")
		if not (folded is Dictionary):
			return
		for typed in ["s", "se", "zzzq", "ser", "SERRA", "x", "", "will o", "dandan"]:
			search.text = typed
			search.text_changed.emit(typed)
			assert_eq(_rows(list), _expected(typed, into_play), "'%s' lists the same rows" % typed)
			assert_same(dialog.get_meta(DuelTryMenu.FOLDED_META, null), folded,
				"'%s': the same folds, kept" % typed)
			if typed == "zzzq":
				assert_eq((folded as Dictionary).size(), CardRegistry.all_names().size(),
					"a key that matches nothing has looked at every name, once")
				for value in CardRegistry.all_names():
					if String((folded as Dictionary)[String(value)]) != CardRegistry.name_key(String(value)):
						fail_test("%s folded as %s" % [value, (folded as Dictionary)[String(value)]])
						return
		if into_play:
			search.text = "unholy str"
			search.text_changed.emit("unholy str")
			assert_eq(_rows(list), ["Unholy Strength"])
			assert_true(list.is_item_disabled(0), "an Aura cannot simply arrive: greyed, as before")
		screen.try_out().close_window()
		await get_tree().process_frame

