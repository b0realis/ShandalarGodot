extends GameTest
## "CHOOSE THE MANA FOR ITS PAYMENTS" AT THE TABLE (the owner, 2026-11-30:
## "For Mana Vault the player should be able to right-click on the card and
## select automatic/manual payment"). The mark is set from the card's
## right-click menu, kept like `Don't auto tap this card`
## (DuelScreen._choose_mana), shown by the reserve strip's marks switch, and
## handed to the seat (HumanAgent.mana_marks). A marked card's payment is
## then put as Word of Command's land questions are — the cards to tap, with
## "Tap the rest for me" as the way back (engine/player_command.gd,
## `pay_by_hand`).

var screen: DuelScreen
var _saved: Variant = null
var _had := false


func before_all() -> void:
	CardRegistry.ensure_loaded()


func before_each() -> void:
	_had = Settings.has_value(NoAutoTapMark.SHOW_KEY)
	_saved = Settings.get_value(NoAutoTapMark.SHOW_KEY, null)
	Settings.set_value(NoAutoTapMark.SHOW_KEY, false)


func after_each() -> void:
	if _had:
		Settings.set_value(NoAutoTapMark.SHOW_KEY, _saved)
	else:
		Settings.clear_value(NoAutoTapMark.SHOW_KEY)
	g = null
	await get_tree().process_frame


func _open() -> void:
	var config := DuelConfig.hotseat_default()
	config.pilots = [null, AiProfile.wizard()]
	config.pace = 0.0
	screen = load("res://game/duel/duel_screen.tscn").instantiate()
	screen.config = config
	add_child_autofree(screen)
	await get_tree().process_frame
	screen.stops.clear_all()
	var game: MtgGame = screen.game
	game._probing = true
	for p in game.players:
		p.hand.clear()
	game.active_player = 0
	game._enter_step(Mtg.STEP_ORDER.find(Mtg.Step.MAIN1))
	game.priority_player = 0
	game._probing = false
	g = game


func _mini_for(node: Node, inst: CardInstance) -> MiniCard:
	if node is MiniCard and (node as MiniCard).instance == inst:
		return node
	for child in node.get_children():
		var found := _mini_for(child, inst)
		if found != null:
			return found
	return null


func _menu_entry(inst: CardInstance) -> int:
	screen._open_card_menu(inst, Vector2(100, 100))
	var at := screen._card_menu.get_item_index(DuelScreen.CARD_MENU_CHOOSE_MANA)
	return at


func _line(choice: PlayerChoice, words: String) -> int:
	var labels := DuelScreen.choice_options(choice)
	for i in labels.size():
		if String(labels[i]).contains(words):
			return i
	return -1


func _land(card_name: String) -> CardInstance:
	for inst in g.players[0].battlefield:
		if inst.data.card_name == card_name:
			return inst
	return null


func test_the_right_click_menu_sets_the_mark_and_the_strip_shows_it() -> void:
	await _open()
	var vault := put_battlefield(0, "Mana Vault")
	var forest := put_battlefield(0, "Forest")
	var nether := put_battlefield(1, "Nether Void")
	screen._refresh()
	var human: HumanAgent = screen._humans[0]
	assert_eq(_menu_entry(forest), -1, "a Forest asks for no payment: no entry")
	screen._card_menu.hide()
	var at := _menu_entry(vault)
	assert_gt(at, -1, "Mana Vault's menu offers the mark")
	if at < 0:
		return
	assert_eq(screen._card_menu.get_item_text(at), "Choose the mana for its payments")
	assert_true(screen._card_menu.is_item_checkable(at))
	assert_false(screen._card_menu.is_item_checked(at), "automatic by default")
	assert_false(screen._card_menu.is_item_disabled(at))
	screen._card_menu.hide()
	assert_false(human.wants_to_choose_mana(g, 0, vault), "default: the planner pays")
	screen._card_menu_inst = vault
	screen._on_card_menu_chosen(DuelScreen.CARD_MENU_CHOOSE_MANA)
	assert_true(screen._choose_mana.has(vault.id))
	assert_true(human.wants_to_choose_mana(g, 0, vault), "the seat is handed the mark")
	assert_eq(screen._prompt_label.text, "Choose the mana for its payments: Mana Vault")
	at = _menu_entry(vault)
	assert_true(screen._card_menu.is_item_checked(at), "ticked")
	screen._card_menu.hide()
	assert_gt(_menu_entry(nether), -1, "an opponent's toll card may be marked too")
	screen._card_menu.hide()
	# THE STRIP'S MARKS SWITCH shows it, with the Don't auto tap marks.
	assert_false(_mini_for(screen, vault).chooses_mana, "hidden while the marks are")
	screen._no_auto_tap_button.button_pressed = true
	await get_tree().process_frame
	var w := _mini_for(screen, vault)
	assert_true(w.chooses_mana, "shown")
	var mark := w.find_child("ChooseManaMark", false, false) as Control
	assert_not_null(mark)
	if mark != null:
		assert_true(mark.visible)
	assert_false(_mini_for(screen, forest).chooses_mana)
	assert_false(w.no_auto_tap, "not the Don't auto tap mark")
	# Untick: automatic again.
	screen._card_menu_inst = vault
	screen._on_card_menu_chosen(DuelScreen.CARD_MENU_CHOOSE_MANA)
	assert_false(screen._choose_mana.has(vault.id))
	assert_false(human.wants_to_choose_mana(g, 0, vault))
	assert_eq(screen._prompt_label.text, "Mana Vault: pays its costs automatically")
	assert_false(_mini_for(screen, vault).chooses_mana, "the mark is gone")
	screen._no_auto_tap_button.button_pressed = false
	await get_tree().process_frame


func test_a_marked_nether_void_asks_through_the_question_window() -> void:
	await _open()
	var nether := put_battlefield(1, "Nether Void")
	for card_name in ["Island", "Swamp", "Mountain", "Plains"]:
		put_battlefield(0, card_name)
	# The mark as the menu sets it (the test above), without the redraw:
	# a redraw lets this stop-less screen pass the player's priority.
	screen._choose_mana[nether.id] = true
	screen._sync_mana_marks()
	var bears := give_hand(0, "Grizzly Bears")
	add_mana(0, Mtg.ManaColor.G, 2)
	assert_eq(g.cast_spell(0, bears, []), "")
	g.pass_priority(0)
	g.pass_priority(1)
	var choice: PlayerChoice = g.awaiting_choice
	assert_not_null(choice, "the toll is held for the player")
	if choice == null:
		return
	assert_eq(choice.kind, PlayerChoice.Kind.YES_NO)
	screen._build_choice_overlay(choice)
	screen._on_choice_option(0)   # pay
	var card_q: PlayerChoice = g.awaiting_choice
	assert_not_null(card_q, "then the card to tap")
	if card_q == null:
		return
	assert_true(screen._humans.has(card_q.pid), "the local player's question")
	assert_eq(card_q.kind, PlayerChoice.Kind.CARD)
	assert_eq(card_q.prompt, "Nether Void: choose a card to tap for mana ({3} left to pay).")
	var lines := DuelScreen.choice_options(card_q)
	assert_eq(lines.size(), 5, "four lands and the way back: %s" % str(lines))
	assert_eq(String(lines[-1]), "Tap the rest for me")
	assert_false(_land("Swamp").tapped, "nothing is tapped before the answer")
	screen._build_choice_overlay(card_q)
	assert_not_null(screen._choice_overlay)
	screen._on_choice_option(_line(card_q, "Swamp"))
	var next_q: PlayerChoice = g.awaiting_choice
	assert_not_null(next_q, "the next card")
	if next_q == null:
		return
	screen._build_choice_overlay(next_q)
	screen._on_choice_option(DuelScreen.choice_options(next_q).size() - 1)   # the way back
	assert_null(g.awaiting_choice)
	assert_eq(bears.zone, Mtg.Zone.STACK, "paid: not countered")
	assert_true(_land("Swamp").tapped, "the land the player named")
	var tapped := 0
	for inst in g.players[0].battlefield:
		if inst.is_land() and inst.tapped:
			tapped += 1
	assert_eq(tapped, 3, "and two more of the planner's")
	assert_eq(g.players[0].mana_pool.total(), 0)
	assert_eq(g.unanswered_choices.size(), 0)
	await get_tree().process_frame
	await get_tree().process_frame
