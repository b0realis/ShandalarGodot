extends GutTest
## THE CARD LIST WITHOUT A STALL (bug campaign of 2026-12-02, A1): a list
## longer than the base game's ([constant CardTradePane.ROWS_AT_ONCE] names:
## any card of one's choice with card packs, a big bag's copies) refilled
## every row in one frame at each pause in the name box and at Escape. Now
## it fills as the traders' list does: the names at once, the card chosen
## and the rows in sight at once, the rest a slice a frame; the rows of a
## longer list left over go a slice a frame, or at once when a key comes
## first. A key pressed before the fill is done reaches a row of this list,
## with its own name. A list of the base game's size fills at once, as
## before.
##
## The names are made up (the card pool's, then marked copies): nothing is
## drawn for them, and no card pack is needed.

var over: CanvasLayer


func before_each() -> void:
	get_viewport().gui_release_focus()
	over = CanvasLayer.new()
	over.layer = 200
	add_child_autofree(over)


func after_each() -> void:
	get_viewport().gui_release_focus()
	Input.flush_buffered_events()


func _names(count: int) -> Dictionary:
	var out := {}
	var base := CardRegistry.all_names()
	var round_no := 0
	while out.size() < count:
		for card_name in base:
			if out.size() >= count:
				break
			out[String(card_name) if round_no == 0 else "%s %d" % [card_name, round_no]] = 1
		round_no += 1
	return out


func _open(count: int) -> CardListPane:
	var list := CardListPane.new()
	list.title = "Pick a card"
	list.cards = _names(count)
	list.picking = true
	list.escape_gives_up = false
	over.add_child(list)
	PaneStyle.centre(list)
	return list


func _rows(list: CardListPane) -> ItemList:
	return list.find_child("ListCards", true, false) as ItemList


## Row [param index] shows its own name.
func _row_right(list: CardListPane, index: int) -> bool:
	var rows := _rows(list)
	return index < rows.item_count and rows.get_item_text(index) == list.names()[index]


## Every row the list's own, and no row left over.
func _all_right(list: CardListPane) -> bool:
	if _rows(list).item_count != list.names().size():
		return false
	for index in list.names().size():
		if not _row_right(list, index):
			return false
	return true


## The frames of the fill, at most [param most].
func _settle(list: CardListPane, most := 120) -> void:
	for i in most:
		if not list.is_processing():
			return
		await wait_process_frames(1)


func _narrow(list: CardListPane, look: String) -> void:
	(list.find_child("ListSearch", true, false) as LineEdit).text = look
	list._fill()


func _key(code: Key) -> void:
	for pressed in [true, false]:
		var key := InputEventKey.new()
		key.keycode = code
		key.physical_keycode = code
		key.pressed = pressed
		Input.parse_input_event(key)
		Input.flush_buffered_events()


func test_a_long_list_fills_a_slice_a_frame_and_ends_whole() -> void:
	var list := _open(3000)
	var rows := _rows(list)
	assert_eq(rows.item_count, 3000, "every row there from the first frame")
	for index in CardTradePane.ROWS_PER_FRAME:
		assert_true(_row_right(list, index), "the first slice set at once: row %d" % index)
	assert_false(_row_right(list, 2999), "the last rows follow later")
	assert_true(list.is_processing(), "a slice a frame")
	await _settle(list)
	assert_false(list.is_processing())
	assert_true(_all_right(list), "every row its own name once filled")
	# Narrowed: the names at once, the rows left over go a slice a frame.
	_narrow(list, "s")
	var narrowed := list.names().size()
	assert_between(narrowed, 200, 2999)
	for card_name in list.names():
		assert_true(card_name.to_lower().contains("s"), card_name)
	assert_gt(rows.item_count, narrowed, "the rows left over not let go in the same frame")
	await _settle(list)
	assert_true(_all_right(list), "narrowed: every row its own, none left over")
	# Escape's whole list again.
	_narrow(list, "")
	assert_eq(rows.item_count, 3000, "grown at once")
	await _settle(list)
	assert_true(_all_right(list), "widened: every row its own")


func test_the_card_chosen_stays_chosen_and_selected_at_once() -> void:
	var list := _open(3000)
	var rows := _rows(list)
	await _settle(list)
	var far := list.names()[2600]
	list.choose(far)
	rows.select(2600)
	var look := far.substr(0, 3).to_lower()
	_narrow(list, look)
	var at := list.names().find(far)
	assert_gt(at, -1)
	assert_eq(list.chosen, far, "narrowed: still chosen")
	assert_eq(Array(rows.get_selected_items()), [at], "its row selected in the same frame")
	assert_true(_row_right(list, at), "and showing its name")
	_narrow(list, "")
	assert_eq(list.chosen, far, "widened: still chosen")
	assert_eq(Array(rows.get_selected_items()), [2600], "its row selected in the same frame")
	assert_true(_row_right(list, 2600))
	_narrow(list, "zzqx")
	assert_eq(list.chosen, "", "a name no longer listed: none chosen")
	assert_eq(rows.item_count, 0, "an empty list shows no row left over")
	await _settle(list)


func test_a_key_before_the_rows_left_over_go_stays_in_the_list() -> void:
	var list := _open(3000)
	var rows := _rows(list)
	await _settle(list)
	await wait_process_frames(1)
	assert_true(rows.has_focus(), "the list has the keys")
	_narrow(list, "s")
	var last := list.names()[list.names().size() - 1]
	list.choose(last)
	rows.select(list.names().size() - 1)
	assert_gt(rows.item_count, list.names().size(), "rows left over still there")
	_key(KEY_DOWN)
	_key(KEY_RIGHT)
	assert_eq(list.chosen, last, "down and right at the end: the last card still chosen")
	assert_eq(rows.item_count, list.names().size(), "the rows left over gone at the key")
	assert_eq(Array(rows.get_selected_items()), [list.names().size() - 1])
	await _settle(list)
	assert_true(_all_right(list))


func test_a_key_before_the_fill_is_done_reaches_a_row_with_its_own_name() -> void:
	var list := _open(3000)
	var rows := _rows(list)
	var got: Array[String] = []
	list.picked.connect(func(card_name: String) -> void: got.append(card_name))
	await _settle(list)
	await wait_process_frames(1)
	_narrow(list, "ser")
	await _settle(list)
	_narrow(list, "")
	assert_true(list.is_processing(), "widened: the fill goes on")
	# No frame passes: the arrows walk past the first slice before it is done.
	for i in 70:
		_key(KEY_DOWN)
	var at: int = rows.get_selected_items()[0]
	assert_gt(at, CardTradePane.ROWS_PER_FRAME, "past the rows set at once")
	assert_eq(list.chosen, list.names()[at], "the row reached is the card chosen")
	assert_true(_row_right(list, at), "and shows its own name")
	_key(KEY_ENTER)
	await wait_process_frames(1)
	assert_eq(got, [list.names()[at]] as Array[String], "Enter picks it")
	await _settle(list)
	assert_true(_all_right(list))


func test_the_pads_first_look_drops_the_rows_left_over() -> void:
	var list := _open(3000)
	var rows := _rows(list)
	await _settle(list)
	_narrow(list, "s")
	assert_gt(rows.item_count, list.names().size())
	var mark := list.pad_first(null)
	assert_not_null(mark, "the pad looks at the list")
	assert_eq(rows.item_count, list.names().size(), "only the list's own rows to walk")
	assert_false(list.pad_walk(Vector2.DOWN, null), "no pad layer: no walk, and no error")
	await _settle(list)


func test_a_list_of_the_base_games_size_fills_at_once() -> void:
	var list := _open(300)
	var rows := _rows(list)
	assert_not_null(list.find_child("ListSearch", true, false), "a long list: the name box")
	assert_true(_all_right(list), "every row at once")
	assert_false(list.is_processing(), "nothing left for later")
	_narrow(list, "s")
	assert_true(_all_right(list), "narrowed at once, no row left over")
	_narrow(list, "")
	assert_true(_all_right(list), "widened at once")
	assert_eq(list.names().size(), 300)
	# By name as the traders list them (issue #28: case and accents folded,
	# CardTradePane.by_name), no longer by the raw code points.
	var sorted := CardTradePane.by_name(list.names())
	assert_eq(list.names(), sorted, "in the order of their names")
