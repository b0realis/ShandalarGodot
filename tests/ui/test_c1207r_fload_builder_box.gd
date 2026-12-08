extends GutTest
## EDIT DECK'S "YOUR HANDICAPS" BOX HOLDS THE KEYS (the robustness campaign
## of 2026-12-07, robshell RS-11): the box the way out puts up for a deck
## the handicaps refuse released the keys, as every builder window does, and
## Tab then walked the whole builder under it — 41 controls, Done among
## them — before Remove These Cards. Now its two buttons hold the keys:
## Edit Deck (the safe answer, as Escape is) has them as it opens, and the
## arrows, a pad's D-pad and Tab go between the two and nowhere else.

const SAVES := "user://adventure_tests_c1207r_fload_builder"

var viewport: SubViewport


func before_each() -> void:
	CardRegistry.ensure_loaded()
	AdventurePlayer.saves_folder = SAVES
	viewport = SubViewport.new()
	viewport.size = Vector2i(1280, 800)
	viewport.gui_disable_input = false
	add_child_autofree(viewport)


func after_each() -> void:
	AdventurePlayer.finish_saves()
	var dir := DirAccess.open(SAVES)
	if dir != null:
		for file_name in dir.get_files():
			dir.remove(file_name)
		DirAccess.remove_absolute(SAVES)
	AdventurePlayer.saves_folder = AdventurePlayer.SAVES_FOLDER
	AdventurePlayer.forget_saves()


func _frames(count := 2) -> void:
	for i in count:
		await get_tree().process_frame


func _action(action: String) -> void:
	var press := InputEventAction.new()
	press.action = action
	press.pressed = true
	viewport.push_input(press)
	var release := InputEventAction.new()
	release.action = action
	release.pressed = false
	viewport.push_input(release)


func _key(code: Key) -> void:
	var press := InputEventKey.new()
	press.keycode = code
	press.physical_keycode = code
	press.pressed = true
	viewport.push_input(press)
	var release := press.duplicate() as InputEventKey
	release.pressed = false
	viewport.push_input(release)


func _focus() -> Control:
	return viewport.gui_get_focus_owner()


func _focus_name() -> String:
	var owner := _focus()
	return "<nothing>" if owner == null else String(owner.name)


func _builder() -> AdventureBuilder:
	var player := AdventurePlayer.new()
	player.difficulty = 1
	player.handicaps = {Handicaps.NO_POWER_NINE: true}
	for card_name in ["Lightning Bolt", "Black Lotus", "Mountain"]:
		player.cards.append({"card": card_name, "decks": [0]})
	var builder := AdventureBuilder.new()
	builder.player = player
	viewport.add_child(builder)
	await _frames(3)
	return builder


func _box(builder: AdventureBuilder) -> Control:
	return builder.find_child("HandicapsBox", true, false) as Control


func test_the_box_holds_the_keys_and_edit_deck_has_them_first() -> void:
	var builder := await _builder()
	var closed := [0]
	builder.closed.connect(func() -> void: closed[0] += 1)
	builder._exit()
	await _frames(2)
	var box := _box(builder)
	assert_not_null(box, "control: the way out asks")
	var remove := box.find_child("RemoveBarred", true, false) as Button
	var edit := box.find_child("EditDeck", true, false) as Button
	assert_not_null(edit, "the box's Edit Deck")
	assert_eq(edit.text, "Edit Deck", "its words as they were")
	assert_eq(_focus(), edit, "Edit Deck, the safe answer, holds the keys as the box opens")
	var seen := {}
	for what in ["ui_focus_next", "ui_focus_next", "ui_focus_prev", "ui_right", "ui_right", "ui_left", "ui_down",
			"ui_up", "ui_down"]:
		_action(what)
		await _frames(1)
		assert_true(_focus() == remove or _focus() == edit, "%s stays on the box's buttons: %s" % [what, _focus_name()])
		seen[_focus_name()] = true
	assert_true(seen.has("RemoveBarred") and seen.has("EditDeck"), "both reached: %s" % [seen.keys()])
	# Enter on Edit Deck: the box goes, the builder stays, the deck as it was.
	edit.grab_focus()
	_key(KEY_ENTER)
	await _frames(2)
	assert_null(_box(builder), "Edit Deck closed the box")
	assert_eq(closed[0], 0, "the builder stays")
	assert_eq(builder.deck.count_of("Black Lotus"), 1, "nothing taken out")
	# Out again: one Tab reaches Remove These Cards, and Enter takes the
	# card out and goes on out.
	builder._exit()
	await _frames(2)
	assert_not_null(_box(builder))
	_action("ui_focus_next")
	await _frames(1)
	assert_eq(_focus_name(), "RemoveBarred", "one Tab: Remove These Cards")
	_key(KEY_ENTER)
	await _frames(2)
	assert_eq(closed[0], 1, "Remove These Cards, and on out")
	assert_false(builder.player.deck_cards().has("Black Lotus"))


func test_escape_on_the_box_is_edit_deck() -> void:
	var builder := await _builder()
	var closed := [0]
	builder.closed.connect(func() -> void: closed[0] += 1)
	builder._exit()
	await _frames(2)
	assert_not_null(_box(builder))
	_key(KEY_ESCAPE)
	await _frames(2)
	assert_null(_box(builder), "Escape closed the box")
	assert_eq(closed[0], 0, "the builder stays")
	assert_eq(builder.deck.count_of("Black Lotus"), 1)
