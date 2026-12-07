extends GutTest
## THE BAR CARDS LIST MADE ONCE (the smoothness campaign of 2026-12-07, F3):
## Embark › Handicap... › Bar cards... made a row for every card again as the
## page opened, at the first letter in "Find a card" and as the box was
## cleared — 70-110 ms each with all ten packs. The rows are made once, a
## few each frame while the handicaps are up, and the name box and Barred
## only pick among them; the list still lists every card, the ticks are the
## player's list, and a row the list hides is freed with the window.


func before_each() -> void:
	CardRegistry.ensure_loaded()
	AdventureSetup.forget()


func after_each() -> void:
	AdventureSetup.forget()


func _window() -> Array:
	var screen: EmbarkScreen = load("res://game/adventure/embark_screen.tscn").instantiate()
	add_child_autofree(screen)
	await get_tree().process_frame
	await get_tree().process_frame
	screen.open_handicaps()
	await get_tree().process_frame
	return [screen, screen._handicaps]


## The rows the list shows, in order.
func _shown(window: HandicapWindow) -> Array[String]:
	var out: Array[String] = []
	var root := window._tree.get_root()
	if root == null:
		return out
	for item in root.get_children():
		out.append(item.get_text(0))
	return out


## Each row shown, by name: its object's id.
func _ids(window: HandicapWindow) -> Dictionary:
	var out := {}
	var root := window._tree.get_root()
	if root != null:
		for item in root.get_children():
			out[item.get_text(0)] = item.get_instance_id()
	return out


## [param window]'s rows made, frames waited for it (at most a few hundred).
func _made(window: HandicapWindow) -> void:
	for i in 600:
		if window.cards_made():
			return
		await get_tree().process_frame


func test_the_rows_are_made_while_the_handicaps_are_up() -> void:
	var made: Array = await _window()
	var window: HandicapWindow = made[1]
	await _made(window)
	var rows := Handicaps.pickable(window.packs)
	assert_eq(_ids(window).size(), rows.size(), "a row a card before Bar cards... is pressed")
	var before := _ids(window)
	window.open_cards()
	assert_eq(_shown(window), window.listed(), "every card, in the list's order")
	var after := _ids(window)
	var same := 0
	for card_name: String in after:
		if int(before.get(card_name, 0)) == int(after[card_name]):
			same += 1
	assert_eq(same, after.size(), "no row made again as the page opens")


func test_the_name_box_and_barred_only_pick_among_the_same_rows() -> void:
	var made: Array = await _window()
	var window: HandicapWindow = made[1]
	window.open_cards()
	await get_tree().process_frame
	var every := _ids(window)
	assert_gt(every.size(), 400)
	assert_eq(_shown(window), window.listed())
	for typed in ["s", "sh", "", "zzzz", ""]:
		window._find.text = typed
		window._fill_cards()
		assert_eq(_shown(window), window.listed(), "'%s': the rows the name box leaves, in order" % typed)
		var ids := _ids(window)
		for card_name: String in ids:
			assert_eq(int(ids[card_name]), int(every.get(card_name, -1)), "'%s': %s the same row, not made again" % [typed, card_name])
			if int(ids[card_name]) != int(every.get(card_name, -1)):
				return
	assert_eq(_shown(window).size(), every.size(), "cleared: every card again")
	# The ticks: the player's list; Barred only: the list alone.
	window.bar("Shivan Dragon")
	window.bar("Serra Angel")
	window._fill_cards()
	for item in window._tree.get_root().get_children():
		assert_eq(item.is_checked(0), item.get_text(0) in ["Serra Angel", "Shivan Dragon"], item.get_text(0))
	window._barred_only.button_pressed = true
	assert_eq(_shown(window), ["Serra Angel", "Shivan Dragon"] as Array[String])
	assert_eq(int(_ids(window)["Serra Angel"]), int(every["Serra Angel"]), "Barred only: the same row")
	window.bar("Serra Angel", false)
	window._fill_cards()
	assert_eq(_shown(window), ["Shivan Dragon"] as Array[String], "allowed again: gone from Barred only")
	window._barred_only.button_pressed = false
	assert_eq(_shown(window).size(), every.size())
	assert_false(window._tree.get_root().get_children()[window.listed().find("Serra Angel")].is_checked(0), "unticked")
	# Back to the handicaps and in again: the same rows.
	window.close_cards()
	window.open_cards()
	var again := _ids(window)
	assert_eq(int(again["Serra Angel"]), int(every["Serra Angel"]), "opened again: the same rows")


func test_a_card_on_the_list_not_installed_gets_a_row_of_its_own() -> void:
	var made: Array = await _window()
	var screen: EmbarkScreen = made[0]
	var window: HandicapWindow = made[1]
	window.open_cards()
	await get_tree().process_frame
	window.close_cards()
	screen.setup.handicaps = {Handicaps.EXCLUDED: ["Nowhere Card"]}
	window.open_cards()
	(window.find_child("BarredOnly", true, false) as CheckBox).button_pressed = true
	assert_eq(_shown(window), ["Nowhere Card"] as Array[String])
	var item := window._tree.get_root().get_first_child()
	assert_true(item.is_checked(0))
	assert_eq(item.get_text(1), HandicapWindow.NOT_INSTALLED)


func test_the_rows_the_list_hides_go_with_the_window() -> void:
	var made: Array = await _window()
	var screen: EmbarkScreen = made[0]
	var window: HandicapWindow = made[1]
	window.open_cards()
	await get_tree().process_frame
	var first: TreeItem = window._tree.get_root().get_first_child()
	window._find.text = "zzzz"
	window._fill_cards()
	assert_eq(_shown(window), [] as Array[String])
	assert_true(is_instance_valid(first), "hidden, kept")
	screen.free()
	await get_tree().process_frame
	assert_false(is_instance_valid(first), "freed with the window: no row left behind")
