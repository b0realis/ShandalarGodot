extends GutTest
## THE NEXT DRAWS AS PICTURES IN THE END OF DUEL WINDOW (campaign
## 2026-12-18, oduel D4; Feature Ledger duel-085). 1997's window drew each
## seat's next draw as a card under its caption (magic.exe
## `post_duel_draws_dialog_proc`, 0x0049d9b4: `DrawFullCard` into a
## rectangle per seat under `Your next draw:` / `%s next draw:`; pointing
## at a card showed it in the Showcase). The owner's pick, "A small cards":
## the two cards side by side under their captions, the table's own small
## card ([MiniCard]), pointing shows it in the Showcase. The captions stay
## 1997's own words — `%s` is the name as it is, no possessive: the 1997
## program fills it from `copy_opponent_name_prefix`, which copies the
## opponent's name and adds nothing (0x00449bef).

const DRAWS_KEY := "SeeNextDrawsAtEndOfDuel"

var screen: DuelScreen
var _had_draws := false
var _draws_value = null


func before_each() -> void:
	_had_draws = Settings.has_value(DRAWS_KEY)
	_draws_value = Settings.get_value(DRAWS_KEY, null) if _had_draws else null
	DuelOptions.set_toggle(DRAWS_KEY, true)


func after_each() -> void:
	if _had_draws:
		Settings.set_value(DRAWS_KEY, _draws_value)
	else:
		Settings.clear_value(DRAWS_KEY)
	screen = null


## A duel screen: the player against the Wizard, or two people at a hotseat.
func _open(hotseat := false) -> void:
	var config := DuelConfig.hotseat_default()
	config.pilots = [null, null] if hotseat else [null, AiProfile.wizard()]
	config.hotseat_privacy = false
	config.pace = 0.0
	screen = load("res://game/duel/duel_screen.tscn").instantiate()
	screen.config = config
	add_child_autofree(screen)
	await get_tree().process_frame


func _on_top(pid: int, card_name: String) -> CardInstance:
	var inst := CardInstance.new(CardRegistry.get_card(card_name), 900 + pid, pid)
	inst.zone = Mtg.Zone.LIBRARY
	screen.game.players[pid].library.append(inst)
	return inst


func _window() -> OriginalDialog:
	screen._show_result_window("You won!")
	for _frame in 3:
		await get_tree().process_frame
	return screen._over_dialog


func _row(dialog: OriginalDialog) -> Control:
	return dialog.body().get_node_or_null(DuelScreen.NEXT_DRAWS_NAME) as Control


func _cards(dialog: OriginalDialog) -> Array[MiniCard]:
	var out: Array[MiniCard] = []
	var row := _row(dialog)
	if row != null:
		for card in row.find_children("*", "MiniCard", true, false):
			out.append(card)
	return out


func _captions(dialog: OriginalDialog) -> Array[String]:
	var out: Array[String] = []
	var row := _row(dialog)
	if row != null:
		for label in row.find_children("*", "Label", true, false):
			if not (label as Label).get_parent() is MiniCard and not _in_card(label):
				out.append((label as Label).text)
	return out


func _in_card(node: Node) -> bool:
	var at := node.get_parent()
	while at != null:
		if at is MiniCard:
			return true
		at = at.get_parent()
	return false


func test_the_next_draws_are_two_small_cards_under_their_captions() -> void:
	await _open()
	var bolt := _on_top(0, "Lightning Bolt")
	var angel := _on_top(1, "Serra Angel")
	var dialog := await _window()
	var cards := _cards(dialog)
	assert_eq(cards.size(), 2, "a small card a seat")
	if cards.size() < 2:
		return
	assert_eq(cards[0].instance, bolt, "the player's first")
	assert_eq(cards[1].instance, angel)
	assert_eq(_captions(dialog), ["Your next draw:",
		"%s next draw:" % screen.game.players[1].player_name] as Array[String],
		"1997's captions, the name with no possessive")
	for line in dialog.body().get_children():
		if line is Label:
			assert_false((line as Label).text.contains("next draw"), "no text row is left")
	var a := cards[0].get_global_rect()
	var b := cards[1].get_global_rect()
	assert_almost_eq(a.end.y, b.end.y, 0.5, "side by side, along their bottoms")
	assert_lt(a.end.x, b.position.x, "and apart")
	var ground := dialog.get_global_rect()
	assert_true(ground.encloses(a) and ground.encloses(b), "inside the window")
	assert_eq(dialog.size.x, 272.0, "the 1997 ground's width")


func test_pointing_at_a_next_draw_shows_it_in_the_showcase() -> void:
	await _open()
	_on_top(0, "Lightning Bolt")
	var angel := _on_top(1, "Serra Angel")
	var dialog := await _window()
	var cards := _cards(dialog)
	assert_eq(cards.size(), 2)
	if cards.size() < 2:
		return
	screen._card_preview.hover_pause_ms = 0
	cards[1].mouse_entered.emit()
	assert_eq(screen._card_preview._shown, angel, "the Showcase reads it")


func test_a_seat_with_no_library_has_no_card_and_the_switch_off_none_at_all() -> void:
	await _open()
	_on_top(0, "Lightning Bolt")
	screen.game.players[1].library.clear()
	var dialog := await _window()
	assert_eq(_cards(dialog).size(), 1, "it drew itself to death: nothing to show")
	assert_eq(_captions(dialog), ["Your next draw:"] as Array[String])
	DuelOptions.set_toggle(DRAWS_KEY, false)
	dialog = await _window()
	assert_null(_row(dialog), "See next draws at end of duel off: no row")


func test_at_a_hotseat_both_seats_are_named() -> void:
	await _open(true)
	_on_top(0, "Lightning Bolt")
	_on_top(1, "Serra Angel")
	var dialog := await _window()
	assert_eq(_captions(dialog), ["%s next draw:" % screen._seat_word(0),
		"%s next draw:" % screen._seat_word(1)] as Array[String], "two people: neither is \"Your\"")
	assert_eq(_cards(dialog).size(), 2)


func test_a_card_nobody_may_see_stays_face_down() -> void:
	# A LAN seat's projection holds the libraries as face-down stand-ins
	# ([SgDuelProjection]); its picture is the card back, never a name.
	await _open()
	var hidden := CardInstance.new(CardData.new("Unknown card", "", 0), -1, 1)
	hidden.zone = Mtg.Zone.LIBRARY
	hidden.face_down = true
	screen.game.players[1].library.append(hidden)
	_on_top(0, "Lightning Bolt")
	var dialog := await _window()
	var cards := _cards(dialog)
	assert_eq(cards.size(), 2)
	if cards.size() == 2:
		assert_true(cards[1].face_down)
		screen._card_preview.hover_pause_ms = 0
		cards[1].mouse_entered.emit()
		assert_ne(screen._card_preview._shown, hidden, "the Showcase is not told it")
