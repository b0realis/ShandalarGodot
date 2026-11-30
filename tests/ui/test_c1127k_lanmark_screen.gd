extends GameTest
## "CHOOSE THE MANA FOR ITS PAYMENTS" ON THE NETWORKED SCREEN (SGManalink
## protocol 33, 2026-11-30 — the owner: "should the mana mark work for a
## LAN guest? — yes, do it"). The right-click entry is no longer greyed at
## a network table: ticking it sends the seat's `mana_mark` op to the
## referee ([SgPracticeMatch]), and the tick and the reserve strip's marks
## are the referee's, read from the view that comes back
## (`presentation.mana_marks` → SgDuelProjection.seat_mana_marks →
## DuelScreen._choose_mana). The guest's seat and the host's own seat (the
## host plays through the same filtered view) both mark; a marked Vault is
## then asked land by land on the guest's own question window. And the
## local table drops a mark whose card leaves play, as the referee does.

var referee: SgPracticeMatch
var revision := 1
var commands: Array = []
var refusals: Array = []
var screen: DuelScreen
var _saved: Variant = null
var _had := false


func before_all() -> void:
	CardRegistry.ensure_loaded()


func before_each() -> void:
	_had = Settings.has_value(NoAutoTapMark.SHOW_KEY)
	_saved = Settings.get_value(NoAutoTapMark.SHOW_KEY, null)
	Settings.set_value(NoAutoTapMark.SHOW_KEY, false)
	super.before_each()
	referee = SgPracticeMatch.new(42)
	referee.game = g
	revision = 1
	commands.clear()
	refusals.clear()
	g.interactive_choices = true
	g.set_agent(0, HumanAgent.new())
	g.set_agent(1, HumanAgent.new())
	advance_to_step(Mtg.Step.MAIN1)


func after_each() -> void:
	if _had:
		Settings.set_value(NoAutoTapMark.SHOW_KEY, _saved)
	else:
		Settings.clear_value(NoAutoTapMark.SHOW_KEY)
	referee = null
	screen = null
	g = null
	await get_tree().process_frame


# ---------------------------------------------------------------- fixture --

func _room(seat: int) -> Dictionary:
	return {"id": "r1", "name": "Mark table", "seat": seat,
		"names": ["Azure Fox", "Amber Owl"], "revision": revision,
		"ready": [true, true], "connected": [true, true], "game": referee.view(seat),
		"deck_names": referee.deck_names.duplicate(), "deck": {}}


func _net_screen(seat: int) -> SgDuelView:
	var viewport := SubViewport.new()
	viewport.size = Vector2i(960, 600)
	add_child_autofree(viewport)
	var view := SgDuelView.new()
	view.stops.from_masks(PackedInt32Array([255, 255, 255, 255]))
	viewport.add_child(view)
	view.action_requested.connect(_act.bind(view, seat))
	view.present(_room(seat), true, false)
	return view


func _act(action: Dictionary, view: SgDuelView, seat: int) -> void:
	commands.append(action.duplicate(true))
	var error := referee.act(seat, action)
	if not error.is_empty():
		refusals.append(error)
		view.show_notice(error)
	else: revision += 1
	view.present.call_deferred(_room(seat), true, false)


func _pump() -> void:
	for i in 8: await get_tree().process_frame


func _local(view: SgDuelView, card: CardInstance) -> CardInstance:
	return view.game.find_instance(view.projection.local_id(referee._handle(int(view._room.seat), card)))


func _mini_for(node: Node, inst: CardInstance) -> MiniCard:
	if node is MiniCard and (node as MiniCard).instance == inst:
		return node
	for child in node.get_children():
		var found := _mini_for(child, inst)
		if found != null:
			return found
	return null


## The entry's index on [param inst]'s right-click menu (-1: not offered),
## the menu left open for the caller to read.
func _menu_entry(on: DuelScreen, inst: CardInstance) -> int:
	on._open_card_menu(inst, Vector2(100, 100))
	return on._card_menu.get_item_index(DuelScreen.CARD_MENU_CHOOSE_MANA)


func _choose_from_menu(on: DuelScreen, inst: CardInstance) -> void:
	on._card_menu.hide()
	on._card_menu_inst = inst
	on._on_card_menu_chosen(DuelScreen.CARD_MENU_CHOOSE_MANA)


func _vault_and_lands(pid: int) -> CardInstance:
	var vault := put_battlefield(pid, "Mana Vault")
	for card_name in ["Island", "Swamp", "Mountain", "Forest", "Plains"]:
		put_battlefield(pid, card_name)
	return vault


## Ticks and unticks the entry on [param seat]'s screen, checking the op,
## the referee, the tick and the strip's mark as each view comes back.
func _marks_from_the_screen(seat: int) -> void:
	var vault := _vault_and_lands(seat)
	var view := _net_screen(seat)
	await _pump()
	var local := _local(view, vault)
	assert_not_null(local, "the Vault on the networked table")
	if local == null:
		return
	var at := _menu_entry(view, local)
	assert_gt(at, -1, "the networked Vault's menu offers the mark")
	if at < 0:
		return
	assert_eq(view._card_menu.get_item_text(at), DuelScreen.CHOOSE_MANA_ENTRY)
	assert_false(view._card_menu.is_item_disabled(at), "no longer greyed at a network table")
	assert_eq(view._card_menu.get_item_tooltip(at), "", "no refusal to explain")
	assert_false(view._card_menu.is_item_checked(at), "automatic by default")
	_choose_from_menu(view, local)
	assert_eq(commands.back(), {"op": "mana_mark", "card": referee._handle(seat, vault), "on": true},
		"ticking sends the seat's op")
	await _pump()
	assert_eq(refusals, [])
	var agent: HumanAgent = g.agents[seat]
	assert_true(agent.wants_to_choose_mana(g, seat, vault), "the referee handed the seat's agent the mark")
	assert_false((g.agents[1 - seat] as HumanAgent).wants_to_choose_mana(g, 1 - seat, vault))
	assert_true(view._choose_mana.has(local.id), "the screen's copy is the referee's")
	at = _menu_entry(view, local)
	assert_true(view._card_menu.is_item_checked(at), "ticked as the view came back")
	view._card_menu.hide()
	assert_false(_mini_for(view, local).chooses_mana, "hidden while the marks are")
	view._no_auto_tap_button.button_pressed = true
	await get_tree().process_frame
	var w := _mini_for(view, local)
	assert_true(w.chooses_mana, "the strip's marks switch shows it")
	var mark := w.find_child("ChooseManaMark", false, false) as Control
	assert_not_null(mark)
	if mark != null:
		assert_true(mark.visible)
	# Untick: the op again, and automatic once the referee says so.
	_choose_from_menu(view, local)
	assert_eq(commands.back(), {"op": "mana_mark", "card": referee._handle(seat, vault), "on": false})
	await _pump()
	assert_false(agent.wants_to_choose_mana(g, seat, vault))
	assert_false(view._choose_mana.has(local.id))
	assert_false(_mini_for(view, local).chooses_mana, "the mark is gone")
	at = _menu_entry(view, local)
	assert_false(view._card_menu.is_item_checked(at))
	view._card_menu.hide()
	view._no_auto_tap_button.button_pressed = false
	await get_tree().process_frame


func test_the_guests_entry_is_enabled_and_sends_the_op() -> void:
	await _marks_from_the_screen(1)


func test_the_hosts_own_seat_marks_at_a_network_table() -> void:
	await _marks_from_the_screen(0)


func test_a_forest_offers_no_mark_on_the_networked_screen() -> void:
	var forest := put_battlefield(1, "Forest")
	var view := _net_screen(1)
	await _pump()
	var local := _local(view, forest)
	assert_eq(_menu_entry(view, local), -1, "a Forest asks for no payment: no entry")
	view._card_menu.hide()


func test_the_guest_is_asked_land_by_land_on_its_own_screen() -> void:
	var vault := _vault_and_lands(1)
	g.tap_permanent(vault)
	var view := _net_screen(1)
	await _pump()
	var local := _local(view, vault)
	if local == null:
		assert_not_null(local)
		return
	_menu_entry(view, local)
	_choose_from_menu(view, local)
	await _pump()
	assert_true((g.agents[1] as HumanAgent).wants_to_choose_mana(g, 1, vault))
	# On to the guest's upkeep at the referee; its Vault's trigger resolves.
	advance_to_step(Mtg.Step.UPKEEP)
	var guard := 0
	while g.awaiting_choice == null and not g.stack.is_empty() and guard < 6:
		assert_ok(referee.act(g.priority_player, {"op": "pass"}))
		guard += 1
	revision += 1
	view.present(_room(1), true, false)
	await _pump()
	assert_not_null(view.game.awaiting_choice, "the guest is asked")
	if view.game.awaiting_choice == null:
		return
	view._on_choice_option(0)   # yes, pay {4}
	await _pump()
	for card_name in ["Swamp", "Mountain", "Forest", "Plains"]:
		var asked: PlayerChoice = view.game.awaiting_choice
		assert_not_null(asked, card_name)
		if asked == null:
			return
		assert_true(asked.prompt.begins_with("Mana Vault: choose a card to tap for mana ("), asked.prompt)
		assert_eq(String(asked.options[-1]), "Tap the rest for me")
		var line := -1
		for i in asked.options.size():
			if String(asked.options[i]).contains(card_name):
				line = i
		assert_gt(line, -1, "%s among %s" % [card_name, str(asked.options)])
		if line < 0:
			return
		view._on_choice_option(line)
		await _pump()
	assert_eq(refusals, [])
	assert_null(g.awaiting_choice)
	assert_false(vault.tapped, "paid: untapped")
	var tapped: Array = []
	for inst in g.players[1].battlefield:
		if inst.is_land() and inst.tapped:
			tapped.append(inst.data.card_name)
	tapped.sort()
	assert_eq(tapped, ["Forest", "Mountain", "Plains", "Swamp"], "the lands the guest named")


# --------------------------------------------------------- the local table --

func _open_local() -> void:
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


func test_the_local_table_drops_a_mark_whose_card_leaves_play() -> void:
	await _open_local()
	var vault := put_battlefield(0, "Mana Vault")
	screen._refresh()
	var human: HumanAgent = screen._humans[0]
	assert_gt(_menu_entry(screen, vault), -1)
	_choose_from_menu(screen, vault)
	assert_true(human.wants_to_choose_mana(g, 0, vault))
	g.return_to_hand(vault)
	screen._refresh()
	assert_false(screen._choose_mana.has(vault.id), "it left play: the mark goes with it")
	assert_false(human.wants_to_choose_mana(g, 0, vault), "and the seat is told")
	g.put_from_hand_into_play(vault, 0)
	screen._refresh()
	assert_false(human.wants_to_choose_mana(g, 0, vault), "back, a new object (CR 400.7), unmarked")
	await get_tree().process_frame
