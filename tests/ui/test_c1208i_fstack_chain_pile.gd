extends GutTest
## THE SPELL CHAIN IS A PILE (issue #23, the owner's pick D, 2026-12-08).
##
## The player: *"When multiple abilities are put on the stack, the appear
## cascading down the left side, but not overlapping at all. When using
## abilities like pumping a creature, it makes for a huge mess of ability
## boxes. Make them stack with a small title bar that is visible for each."*
## Every entry but the top of the chain now slides under the next and shows
## its card's name bar alone ([constant CardPile.OVERLAP], the land piles'
## strip); only the top of the chain, the object that resolves next, keeps
## its tan band and shows whole. One object stands exactly as it did. The
## pile hangs from y 150 while it ends above the Situation Bar and RISES,
## title band and all, when it does not; past the screen's top the oldest
## go under the title band, counted. The pointer over a covered name bar
## lifts that entry whole.

var screen: DuelScreen
var _next_id := 96100
const SCREEN := Vector2(1280, 800)
const NAME_BAR := CardPile.OVERLAP


func before_each() -> void:
	screen = load("res://game/duel/duel_screen.tscn").instantiate()
	add_child_autofree(screen)
	screen.set_anchors_preset(Control.PRESET_TOP_LEFT)
	screen.size = SCREEN
	await get_tree().process_frame
	await get_tree().process_frame


func after_each() -> void:
	await get_tree().process_frame


func _push(card_name: String, controller := 0) -> StackItem:
	var data := CardRegistry.get_card(card_name)
	assert_not_null(data, card_name)
	var inst := CardInstance.new(data, _next_id, controller)
	_next_id += 1
	screen.game._instances[inst.id] = inst
	var item := StackItem.new()
	item.kind = Mtg.StackKind.SPELL
	item.controller = controller
	item.card = inst
	item.description = "%s (test)" % card_name
	screen.game.stack.append(item)
	return item


## [param count] Lightning Bolts on the chain — spells, so never one entry.
func _chain(count: int) -> Array[Control]:
	for i in count:
		_push("Lightning Bolt", i % 2)
	screen._refresh()
	await get_tree().process_frame
	await get_tree().process_frame
	return _shown()


func _shown() -> Array[Control]:
	var out: Array[Control] = []
	for child in screen._chain_box.get_children():
		if (child as Control).visible:
			out.append(child as Control)
	return out


func _band(entry: Control) -> Control:
	return entry.get_child(0) as Control


func _bar() -> Rect2:
	return screen._situation_bar.get_global_rect()


func test_one_object_stands_exactly_as_it_did() -> void:
	var entries := await _chain(1)
	assert_eq(entries.size(), 1)
	var rect := entries[0].get_global_rect()
	assert_almost_eq(rect.position.y, 150.0, 0.5, "at the top of the column, as always")
	assert_almost_eq(rect.size.x, MiniCard.SIZE.x, 0.5, "one card wide")
	assert_true(_band(entries[0]).visible, "its tan band over it")
	assert_almost_eq(rect.size.y,
		_band(entries[0]).size.y + MiniCard.SIZE.y, 0.5, "and its whole card")
	var head: Rect2 = screen._chain_head.get_global_rect()
	assert_almost_eq(head.end.y, 148.0, 0.5, "the title band where it stood")


func test_a_covered_entry_shows_its_name_bar_alone() -> void:
	var entries := await _chain(6)
	assert_eq(entries.size(), 6, "control: one entry an object")
	for i in entries.size() - 1:
		assert_false(_band(entries[i]).visible, "entry %d: no band while covered" % i)
		assert_almost_eq(entries[i + 1].position.y - entries[i].position.y, NAME_BAR, 0.5,
			"entry %d shows its card's name bar, as a card in a land pile does" % i)
	assert_true(_band(entries[-1]).visible, "the top of the chain keeps its band")
	assert_almost_eq(entries[-1].size.y, _band(entries[-1]).size.y + MiniCard.SIZE.y, 0.5,
		"and shows whole")


func test_six_objects_fit_above_the_bar_from_the_old_top() -> void:
	var entries := await _chain(6)
	assert_almost_eq(entries[0].get_global_rect().position.y, 150.0, 0.5,
		"six still hang from y 150")
	assert_lte(entries[-1].get_global_rect().end.y, _bar().position.y,
		"and end above the Situation Bar — where two stood apart before")


func test_a_taller_pile_rises_with_its_title_band() -> void:
	var entries := await _chain(12)
	assert_eq(entries.size(), 12, "twelve all show")
	var first := entries[0].get_global_rect()
	assert_lt(first.position.y, 150.0, "the pile rose")
	var head: Rect2 = screen._chain_head.get_global_rect()
	assert_almost_eq(head.end.y, first.position.y - 2.0, 0.5, "the title band rose with it")
	assert_gte(head.position.y, -0.5, "and stays on the screen")
	for i in entries.size():
		assert_false(entries[i].get_global_rect().intersects(_bar()),
			"entry %d clear of the Situation Bar" % i)


func test_no_entry_lies_under_the_situation_bar() -> void:
	for count in [2, 3, 4, 6, 9, 13]:
		screen.game.stack.clear()
		var entries := await _chain(count)
		for i in entries.size():
			assert_false(entries[i].get_global_rect().intersects(_bar()),
				"%d on the chain: entry %d clear of the bar" % [count, i])


func test_past_the_screens_top_the_oldest_go_under_the_title_band() -> void:
	var entries := await _chain(40)
	assert_gt(entries.size(), 1)
	assert_lt(entries.size(), 40, "not all forty show")
	var last: Control = screen._chain_box.get_child(39)
	assert_true(last.visible, "the top of the chain always shows")
	assert_string_contains(screen._chain_head_text(), "%d not shown" % (40 - entries.size()),
		"the title band counts the rest: %s" % screen._chain_head_text())
	var head: Rect2 = screen._chain_head.get_global_rect()
	for i in entries.size():
		var rect := entries[i].get_global_rect()
		assert_gte(rect.position.y, head.end.y, "entry %d under the title band" % i)
		assert_lte(rect.end.y, _bar().position.y, "entry %d above the bar" % i)


func test_the_next_object_takes_the_band_when_the_top_resolves() -> void:
	await _chain(3)
	screen.game.stack.pop_back()
	screen._refresh()
	await get_tree().process_frame
	await get_tree().process_frame
	var entries := _shown()
	assert_eq(entries.size(), 2)
	assert_false(_band(entries[0]).visible)
	assert_true(_band(entries[1]).visible, "the new top of the chain wears the band again")


func test_the_pointer_lifts_a_covered_entry_whole() -> void:
	var entries := await _chain(6)
	var column = screen._chain_box
	if not column.has_method("lift_at"):
		fail_test("the chain lifts nothing")
		return
	var y_before := entries[2].position.y
	var lifted: Control = column.lift_at(entries[2].position + Vector2(20.0, NAME_BAR * 0.5))
	assert_eq(lifted, entries[2], "the name bar under the pointer names its entry")
	for i in entries.size():
		if i != 2:
			assert_gt(entries[2].z_index, entries[i].z_index,
				"the lifted entry is drawn over entry %d" % i)
	assert_almost_eq(entries[2].position.y, y_before, 0.5,
		"it does not move: its name bar stays under the pointer, so a click still names it")
	assert_false(_band(entries[2]).visible, "its card lifts, not a band")
	lifted = column.lift_at(entries[3].position + Vector2(20.0, NAME_BAR * 0.5))
	assert_eq(lifted, entries[3], "down the pile, the next one")
	assert_eq(entries[2].z_index, entries[0].z_index, "and the first drops back")
	assert_null(column.lift_at(entries[5].position + Vector2(20.0, 60.0)),
		"the top of the chain shows whole already")
	assert_null(column.lift_at(Vector2(-30.0, entries[1].position.y + 4.0)), "off the pile: none")
	assert_eq(entries[3].z_index, entries[0].z_index)


## The arithmetic on its own: heights oldest first (the last whole), the
## strip each covered one shows, the bar's top and the highest the pile may
## rise to. Returns (how many go under the band, where the first starts).
func test_the_pile_arithmetic() -> void:
	var column = screen._chain_box
	if not column.has_method("pile"):
		fail_test("the chain is no pile")
		return
	var heights: Array[float] = [106.0, 106.0, 126.0]
	var strips: Array[float] = [17.0, 17.0, 17.0]
	assert_eq(column.pile(heights, strips, 226.0, -114.0), Vector2(0.0, 0.0),
		"fits: hangs from the top")
	heights.clear()
	strips.clear()
	for i in 12:
		heights.append(106.0)
		strips.append(17.0)
	heights[11] = 126.0
	assert_eq(column.pile(heights, strips, 226.0, -114.0), Vector2(0.0, 226.0 - 313.0),
		"twelve: risen so the top of the chain ends at the bar")
	heights.clear()
	strips.clear()
	for i in 40:
		heights.append(106.0)
		strips.append(17.0)
	heights[39] = 126.0
	assert_eq(column.pile(heights, strips, 226.0, -114.0), Vector2(27.0, 226.0 - 330.0),
		"forty: the oldest 27 under the band, the rest risen")


## A spell with text-change ghosts fanned over its card shows the fan AND
## its name bar while covered.
func test_a_covered_strip_keeps_a_ghost_fan_in_sight() -> void:
	var column = screen._chain_box
	if not column.has_method("covered_strip"):
		fail_test("the chain is no pile")
		return
	var entry := VBoxContainer.new()
	add_child_autofree(entry)
	var band := PanelContainer.new()
	band.set_meta(&"chain_band", true)   # ChainColumn.BAND
	band.custom_minimum_size = Vector2(132, 20)
	entry.add_child(band)
	var room := Control.new()
	room.custom_minimum_size = Vector2(132, MiniCard.SIZE.y + 36.0)
	entry.add_child(room)
	assert_almost_eq(float(column.covered_strip(entry)), 36.0 + NAME_BAR, 0.5)
	room.custom_minimum_size = MiniCard.SIZE
	assert_almost_eq(float(column.covered_strip(entry)), NAME_BAR, 0.5)


## The pad's hop aims at the middle of what is seen of a target, and a
## covered card's middle lies under the pile: each covered card carries
## its name bar as a hop target that passes the pointer on to the card.
func test_a_covered_name_bar_is_a_hop_target_that_hands_on_to_its_card() -> void:
	var entries := await _chain(4)
	for i in entries.size():
		var card := entries[i].get_child(1) as Control
		var bar := card.get_node_or_null("ChainNameBar") as Control
		if i < entries.size() - 1:
			assert_not_null(bar, "entry %d: a name bar to hop to" % i)
			if bar == null:
				continue
			assert_true(bar.visible and bar.has_meta("pad_target"), "entry %d: a hop target" % i)
			assert_eq(bar.mouse_filter, Control.MOUSE_FILTER_PASS, "the click is the card's")
			assert_almost_eq(bar.size.y, NAME_BAR, 0.5, "the bar the pile shows")
		else:
			assert_true(bar == null or not bar.visible, "the whole top card needs none")


func test_the_keys_walk_the_pile_one_entry_at_a_time() -> void:
	var entries := await _chain(6)
	for i in entries.size():
		var card := entries[i].get_child(1) as Control
		if i > 0:
			assert_eq(card.get_node_or_null(card.focus_neighbor_top), entries[i - 1].get_child(1),
				"up from entry %d: the one before" % i)
		if i < entries.size() - 1:
			assert_eq(card.get_node_or_null(card.focus_neighbor_bottom), entries[i + 1].get_child(1),
				"down from entry %d: the one after" % i)


func test_the_focus_on_a_covered_card_lifts_it() -> void:
	var entries := await _chain(5)
	var card := entries[1].get_child(1) as Control
	card.grab_focus()
	await get_tree().process_frame
	assert_eq(screen._chain_box.lifted, entries[1], "the focused card shows whole")
	(entries[4].get_child(1) as Control).grab_focus()
	await get_tree().process_frame
	assert_null(screen._chain_box.lifted, "and drops when the focus moves to the top")
	card.release_focus()
