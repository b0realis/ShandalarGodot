extends GutTest
## TEST HANDS KEEPS ITS ROWS (smoothness campaign 2026-12-16, sshell-2): a
## card added or taken out made the seat's whole list again (56 ms at 120
## cards, 95 ms at 240); now only the lines that changed are made, and the
## list reads exactly as one made whole — names, extra marks, boxes, the
## order — with every box and × still acting on its own card.

var bench: TestHandsScreen


func _config() -> DuelConfig:
	var config := DuelConfig.vs_ai_default(AiProfile.wizard())
	config.deck_names[0] = "White Knights"
	config.deck_names[1] = "Slan's Raiders"
	return config


func _bench() -> TestHandsScreen:
	var made: TestHandsScreen = load("res://game/test_hands_screen.tscn").instantiate()
	made.config = _config()
	add_child_autofree(made)
	return made


func before_each() -> void:
	Settings.clear_value(TestHandsScreen.LAST_KEY)
	Settings.clear_value(TestHandsScreen.SAVED_KEY)
	bench = _bench()
	await get_tree().process_frame


func after_each() -> void:
	Settings.clear_value(TestHandsScreen.LAST_KEY)
	Settings.clear_value(TestHandsScreen.SAVED_KEY)
	SetupScreen.forget_choices()
	await get_tree().process_frame


## What a seat's list shows, line by line: every label's and box's words,
## each box's state and whether it shows, each tooltip.
static func _reading(lists: Control) -> Array:
	var out: Array = []
	for line in lists.get_children():
		var parts: Array = [line.get_class()]
		for node in [line] + line.find_children("*", "Control", true, false):
			if node is Label:
				parts.append("L:%s|%s" % [(node as Label).text, (node as Label).tooltip_text])
			elif node is CheckBox:
				var box := node as CheckBox
				parts.append("B:%s|%s|%s|%s" % [box.text, box.button_pressed, box.visible, box.tooltip_text])
			elif node is Button:
				parts.append("U:%s|%s" % [(node as Button).text, (node as Button).tooltip_text])
		out.append(parts)
	return out


## The same position read by a bench that opened on it, its lists made
## whole from nothing.
func _fresh_reading(pid: int) -> Array:
	var config := _config()
	config.position = bench.test_position.duplicate_position()
	var fresh: TestHandsScreen = load("res://game/test_hands_screen.tscn").instantiate()
	fresh.config = config
	add_child_autofree(fresh)
	return _reading(fresh._seat_lists[pid])


func _table_names() -> Array[String]:
	return bench.test_position.names_in(0, DuelPosition.TABLE)


func test_one_more_card_makes_one_row_and_keeps_the_rest() -> void:
	var names := ["Grizzly Bears", "Forest", "Serra Angel", "Plains", "Llanowar Elves"]
	for n in 110:
		bench.add_card(0, DuelPosition.TABLE, names[n % names.size()])
	var lists := bench._seat_lists[0]
	var before := {}
	for child in lists.get_children():
		before[child.get_instance_id()] = true
	bench.add_card(0, DuelPosition.TABLE, "Shivan Dragon")
	var made := 0
	for child in lists.get_children():
		if not before.has(child.get_instance_id()):
			made += 1
	assert_eq(made, 1, "the new card's row alone is made")
	assert_eq(lists.get_child_count(), before.size() + 1, "nothing else made or let go")
	assert_eq(_reading(lists), _fresh_reading(0), "it reads as a list made whole")


func test_the_list_reads_as_one_made_whole_after_every_change() -> void:
	var lists := bench._seat_lists[0]
	# White Knights holds Plains but no Shivan Dragon: an extra.
	for card in ["Plains", "Shivan Dragon", "Plains", "Savannah Lions"]:
		bench.add_card(0, DuelPosition.TABLE, card)
	bench.add_card(0, DuelPosition.HAND, "Plains")
	bench.add_card(0, DuelPosition.GRAVEYARD, "Swords to Plowshares")
	assert_eq(_reading(lists), _fresh_reading(0), "after adds")
	bench.test_position.set_tapped(0, 3, true)
	bench.test_position.set_sick(0, 3, true)
	# The first card taken out with its own ×: the rows after it move up.
	var first_x := _x_of(lists, DuelPosition.TABLE, 0)
	first_x.pressed.emit()
	assert_eq(_table_names(), ["Shivan Dragon", "Plains", "Savannah Lions"] as Array[String])
	assert_eq(_reading(lists), _fresh_reading(0), "after a × at the top, the boxes their cards'")
	# The extra mark follows the copies (one Plains less on the table).
	bench.test_position.clear_zone(0, DuelPosition.HAND)
	for n in 30:
		bench.test_position.add(0, DuelPosition.HAND, "Plains")
	bench._changed(0, DuelPosition.HAND)
	assert_eq(_reading(lists), _fresh_reading(0), "after a hand too big for the deck's Plains")
	# A position loaded whole (a saved test, Clear all).
	var other := DuelPosition.new()
	other.add(0, DuelPosition.TABLE, "Savannah Lions")
	other.add(0, DuelPosition.TABLE, "Plains")
	other.set_tapped(0, 0, true)
	bench.test_position = other
	bench._refresh_all()
	assert_eq(_reading(lists), _fresh_reading(0), "after a position loaded")
	bench.test_position.clear_zone(0, DuelPosition.TABLE)
	bench._changed(0, DuelPosition.TABLE)
	assert_eq(_reading(lists), _fresh_reading(0), "after Clear: (none)")


## The × of [param zone]'s [param index]th card on seat 1's list.
func _x_of(lists: Control, zone: String, index: int) -> Button:
	var seen := -1
	var in_zone := false
	for line in lists.get_children():
		var key: Variant = line.get_meta(&"line", null)
		if key is Array and (key as Array).size() > 1:
			in_zone = String(key[1]) == zone
		if in_zone and key is Array and String(key[0]) == TestHandsScreen.CARD_LINE:
			seen += 1
			if seen == index:
				var buttons := line.find_children("*", "Button", true, false).filter(
					func(b: Node) -> bool: return not (b is CheckBox))
				return buttons[-1] as Button
	return null


func test_a_kept_row_acts_on_its_own_card() -> void:
	var lists := bench._seat_lists[0]
	for card in ["Plains", "Savannah Lions", "Serra Angel", "Plains"]:
		bench.add_card(0, DuelPosition.TABLE, card)
	var angel_row: Control = null
	for line in lists.get_children():
		if String((line.get_meta(&"line", [""]) as Array)[0]) == TestHandsScreen.CARD_LINE \
				and String(line.get_meta(&"line")[2]) == "Serra Angel":
			angel_row = line
	assert_not_null(angel_row)
	_x_of(lists, DuelPosition.TABLE, 0).pressed.emit()
	assert_true(is_instance_valid(angel_row) and angel_row.get_parent() == lists, "the Angel's row is kept")
	assert_eq(int(angel_row.get_meta(&"index")), 1, "now the second card")
	(angel_row.get_node(^"Tapped") as CheckBox).button_pressed = true
	assert_true(bool(bench.test_position.table_entry(0, 1)["tapped"]), "its box taps the Angel")
	assert_false(bool(bench.test_position.table_entry(0, 0)["tapped"]))
	(angel_row.get_node(^"Sick") as CheckBox).button_pressed = true
	assert_true(bool(bench.test_position.table_entry(0, 1)["sick"]))
	var x := angel_row.find_children("*", "Button", true, false).filter(
		func(b: Node) -> bool: return not (b is CheckBox))[-1] as Button
	x.pressed.emit()
	assert_eq(_table_names(), ["Savannah Lions", "Plains"] as Array[String], "its × takes the Angel out")
	assert_eq(_reading(lists), _fresh_reading(0))
