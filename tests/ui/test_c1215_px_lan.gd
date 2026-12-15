extends GameTest
## THE LAN TABLE'S HALF OF THE X WINDOW AND OF THE FACE-DOWN TURN (campaign
## 2026-12-15, X1 and X3) — the real shared screen ([SgDuelView]) fed the
## referee's own view over the wire format ([SgPracticeMatch.view]).
##
## X1: the referee works `(max: %d)` out for both seats of its table, and it
## asks the engine's bound now (`SgPayment.budget` -> `MtgGame.max_x`) — the
## number the local window prints. A charged mana battery counts its
## counters in the guest's window, and the X it buys is paid: by the
## double-click (the fewest counters, unasked) and after a plain OK (the
## cast waits for its mana).
##
## X3: the referee sends a face-down permanent to both seats as a nameless
## face with `masked` and `tapped` set. The guest's table is the same small
## card, so a tapped one turns there too and wears the bar and the mark.

var referee: SgPracticeMatch
var revision := 1
var refusals: Array = []


func before_each() -> void:
	super()
	referee = SgPracticeMatch.new(42)
	referee.game = g
	g.interactive_choices = true
	g.set_agent(0, HumanAgent.new())
	g.set_agent(1, HumanAgent.new())
	revision = 1
	refusals.clear()


func after_each() -> void:
	referee = null
	g = null
	for n in [8, 9]:
		CardPacks.set_enabled("pack-%d" % n, false)


func _room(seat := 0) -> Dictionary:
	return {"id": "r1", "name": "c1215", "seat": seat, "names": ["One", "Two"],
		"revision": revision, "ready": [true, true], "connected": [true, true],
		"game": referee.view(seat), "deck_names": referee.deck_names.duplicate(), "deck": {}}


func _screen(seat := 0) -> SgDuelView:
	var viewport := SubViewport.new()
	viewport.size = Vector2i(960, 600)
	add_child_autofree(viewport)
	var screen := SgDuelView.new()
	screen.stops.from_masks(PackedInt32Array([255, 255, 255, 255]))
	viewport.add_child(screen)
	screen.action_requested.connect(func(action: Dictionary) -> void:
		var error := referee.act(seat, action)
		if not error.is_empty():
			refusals.append(error)
			screen.show_notice(error)
		else: revision += 1
		screen.present.call_deferred(_room(seat), true, false))
	screen.present(_room(seat), true, false)
	return screen


func _local(screen: SgDuelView, card: CardInstance, seat := 0) -> CardInstance:
	return screen.game.find_instance(screen.projection.local_id(referee._handle(seat, card)))


func _pump() -> void:
	for i in 8: await get_tree().process_frame


func _mini_for(node: Node, inst: CardInstance) -> MiniCard:
	if node is MiniCard and (node as MiniCard).instance == inst:
		return node
	for child in node.get_children():
		var found := _mini_for(child, inst)
		if found != null:
			return found
	return null


func _battery_board() -> Array:
	advance_to_step(Mtg.Step.MAIN1)
	put_battlefield(0, "Mountain")
	put_battlefield(0, "Mountain")
	var battery := put_battlefield(0, "Red Mana Battery")
	battery.counters["charge"] = 3
	var spell := give_hand(0, "Earthquake")
	g.recalculate()
	return [spell, battery]


# ------------------------------------------------------------ X1: the window --

func test_the_guests_window_counts_a_charged_battery() -> void:
	var made := _battery_board()
	var spell: CardInstance = made[0]
	var screen := _screen()
	screen._on_card_clicked(_local(screen, spell))
	assert_not_null(screen._x_dialog, "the X question is up")
	if screen._x_dialog == null:
		return
	assert_eq(int(screen._x_spin.max_value), 5, "(max: 5): the three counters counted")
	assert_eq(int(screen._x_spin.max_value), g.max_x(0, spell), "the engine's bound")


func test_the_guests_double_click_pays_with_the_counters() -> void:
	var made := _battery_board()
	var spell: CardInstance = made[0]
	var battery: CardInstance = made[1]
	var screen := _screen()
	screen._auto_cast(_local(screen, spell))
	await _pump()
	assert_eq(refusals, [])
	assert_null(g.awaiting_choice, "nobody was asked how many counters")
	assert_eq(spell.zone, Mtg.Zone.STACK)
	if not g.stack.is_empty():
		assert_eq(g.stack.back().x_value, 5)
	assert_eq(int(battery.counters.get("charge", 0)), 0)
	assert_eq(g.players[0].mana_pool.total(), 0)


func test_an_x_the_window_offered_waits_for_its_mana() -> void:
	# OK at the max without paying first: the referee's view says the
	# payment is in reach (it said out of reach while it read the battery as
	# one mana, and the guest's screen dropped the cast) and the seat pays
	# by hand — the battery asks its question.
	var made := _battery_board()
	var spell: CardInstance = made[0]
	var battery: CardInstance = made[1]
	var screen := _screen()
	screen._on_card_clicked(_local(screen, spell))
	assert_not_null(screen._x_dialog)
	if screen._x_dialog == null:
		return
	screen._x_spin.value = 5
	screen._on_x_confirmed()
	await _pump()
	assert_eq(refusals.size(), 1, "the referee says it is not paid yet")
	if refusals.size() == 1:
		assert_true(MtgGame.is_unpaid_refusal(refusals[0]))
	assert_false(referee.actions.draft.is_empty(), "and holds the announcement open")
	assert_true(referee.actions.payment_reachable(), "in reach: the counters counted")
	assert_eq(screen.mode, DuelScreen.Mode.PAYING, "so the guest's cast waits for its mana")
	assert_ok(g.tap_for_mana(0, battery))
	assert_not_null(g.awaiting_choice, "the battery asks how many counters")


func test_a_spell_without_x_is_priced_as_it_was() -> void:
	# The owner's pick was the X window only: a six-mana spell beside the
	# charged battery is not in reach of the referee's payment either.
	advance_to_step(Mtg.Step.MAIN1)
	put_battlefield(0, "Mountain")
	put_battlefield(0, "Mountain")
	var battery := put_battlefield(0, "Red Mana Battery")
	battery.counters["charge"] = 3
	var dragon := give_hand(0, "Shivan Dragon")
	g.recalculate()
	assert_false(SgPayment.affordable(g, 0, dragon, true), "not marked castable")
	assert_false(referee.actions.draft_has_x())


func test_shifting_wall_under_a_helm_reads_the_same_at_both_tables() -> void:
	CardPacks.set_enabled("pack-8", true)
	CardPacks.set_enabled("pack-9", true)
	CardRegistry.ensure_loaded()
	advance_to_step(Mtg.Step.MAIN1)
	for _n in 5:
		put_battlefield(0, "Mountain")
	put_battlefield(0, "Helm of Awakening")
	var wall := give_hand(0, "Shifting Wall")
	g.recalculate()
	var screen := _screen()
	screen._on_card_clicked(_local(screen, wall))
	assert_not_null(screen._x_dialog)
	if screen._x_dialog == null:
		return
	assert_eq(int(screen._x_spin.max_value), 6)
	assert_eq(g.max_x(0, wall), 6)


# ------------------------------------------- X3: the face-down card, turned --

func _masked_under_kismet() -> CardInstance:
	advance_to_step(Mtg.Step.MAIN1)
	put_battlefield(1, "Kismet")
	g.recalculate()
	var angel := give_hand(0, "Serra Angel")
	g.put_from_hand_face_down(angel, 0)
	assert_true(angel.face_down and angel.tapped, "control: face down and tapped")
	return angel


func test_the_wire_says_tapped_and_masked_and_names_nothing() -> void:
	var angel := _masked_under_kismet()
	for seat in 2:
		var view: Dictionary = referee.view(seat)
		var found := {}
		for row in view["players"][0]["battlefield"]:
			if row is Dictionary and String(row.get("id", "")) == String(referee._handle(seat, angel)):
				found = row
		assert_false(found.is_empty(), "seat %d is sent the card" % seat)
		if found.is_empty():
			continue
		assert_true(bool(found.get("tapped", false)), "tapped is on the wire")
		assert_true(bool(found.get("masked", false)), "and so is face down")
		assert_eq(String(found.get("name", "")), "Face-down creature", "no identity, the controller's seat included")


func test_the_guests_table_turns_the_tapped_card_back() -> void:
	var angel := _masked_under_kismet()
	for seat in 2:
		var screen := _screen(seat)
		await _pump()
		var local := _local(screen, angel, seat)
		assert_not_null(local, "seat %d: the card is in the view" % seat)
		if local == null:
			continue
		assert_true(local.face_down, "a card back")
		assert_true(local.tapped)
		var card := _mini_for(screen, local)
		assert_not_null(card, "on the table")
		if card == null:
			continue
		assert_true(card.face_down)
		assert_true(card.wants_rotation())
		assert_true(card.turns_when_tapped(), "seat %d: it stands in a turned slot" % seat)
		assert_eq(card.rotation_degrees, MiniCard.TAP_TURN_DEGREES)
		assert_true(card._tap_mark.visible, "with the mark")
		assert_true(card._tap_wash.visible, "and the dark bar")
		assert_false(card._name_label.visible, "and nothing of the Angel")
