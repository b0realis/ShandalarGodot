extends GutTest
## TAKING A MANA TAP BACK AT THE DUEL SCREEN (campaign 1215, U1; Options'
## `Take back mana`, [ManaTakeback]).
##
## The owner's two doors: a click on the land just tapped untaps it and
## takes its mana back, and Cancel gives back the lands tapped for the
## spell it cancels. Pinned here: both doors, the three refusals in the
## bar's own words, a card with an ability of its own keeping its menu, a
## cast paid by hand, and THE SWITCH OFF IS TODAY — the second click
## answers as it always did, Cancel leaves the mana, and a seeded duel's
## log is the same byte for byte with the switch off, with it on and
## unused, and with taps taken back along the way.

const KEY := Settings.TAKE_BACK_MANA
const BY_HAND := Settings.CHOOSE_MANA

var screen: DuelScreen
var g: MtgGame
var _saved := {}


func before_each() -> void:
	for key in [KEY, BY_HAND]:
		_saved[key] = Settings.get_value(key, null) if Settings.has_value(key) else null
	Settings.set_value(KEY, true)
	Settings.clear_value(BY_HAND)
	screen = await _table()


func after_each() -> void:
	for key in _saved:
		if _saved[key] == null:
			Settings.clear_value(key)
		else:
			Settings.set_value(key, _saved[key])


## A table in seat 0's first main phase, its hand and pool empty.
func _table(seed_value := 0) -> DuelScreen:
	var table: DuelScreen = load("res://game/duel/duel_screen.tscn").instantiate()
	if seed_value != 0:
		var config := DuelConfig.hotseat_default()
		config.rng_seed = seed_value
		table.config = config
	add_child_autofree(table)
	await get_tree().process_frame
	g = table.game
	g.active_player = 0
	g._enter_step(Mtg.STEP_ORDER.find(Mtg.Step.MAIN1))
	g.priority_player = 0
	g.players[0].hand.clear()
	g.players[0].mana_pool.clear()
	table.mode = DuelScreen.Mode.NORMAL
	table._refresh()
	return table


func _put(pid: int, card_name: String) -> CardInstance:
	var inst := CardInstance.new(CardRegistry.get_card(card_name), g._next_instance_id, pid)
	g._next_instance_id += 1
	g._instances[inst.id] = inst
	g._put_on_battlefield(inst, pid)
	inst.summoning_sick = false
	return inst


func _give(card_name: String) -> CardInstance:
	var inst := CardInstance.new(CardRegistry.get_card(card_name), g._next_instance_id, 0)
	g._next_instance_id += 1
	g._instances[inst.id] = inst
	inst.zone = Mtg.Zone.HAND
	g.players[0].hand.append(inst)
	return inst


func _bar() -> String:
	return screen._prompt_label.text


func _pool() -> ManaPool:
	return g.players[0].mana_pool


# -------------------------------------------- A: click the land again --

func test_a_second_click_untaps_the_land_and_takes_its_mana_back() -> void:
	var forest := _put(0, "Forest")
	g.recalculate()
	screen._on_card_clicked(forest)
	assert_true(forest.tapped, "control: the click taps, as always")
	assert_eq(_pool().total_of(Mtg.ManaColor.G), 1)
	screen._on_card_clicked(forest)
	assert_false(forest.tapped, "the second click untaps it")
	assert_eq(_pool().total(), 0, "and its mana leaves the pool")
	assert_eq(_bar(), "Forest untapped. Its mana is taken back.")
	screen._on_card_clicked(forest)
	assert_true(forest.tapped, "a third click taps it again")
	assert_eq(_pool().total(), 1)


func test_any_of_the_lands_tapped_in_any_order() -> void:
	var forest := _put(0, "Forest")
	var mountain := _put(0, "Mountain")
	var elves := _put(0, "Llanowar Elves")
	g.recalculate()
	for card in [forest, mountain, elves]:
		screen._on_card_clicked(card)
	assert_eq(_pool().total(), 3)
	screen._on_card_clicked(forest)
	assert_false(forest.tapped)
	assert_true(mountain.tapped)
	screen._on_card_clicked(elves)
	assert_false(elves.tapped, "an Elf's tap goes back like a land's")
	assert_eq(_bar(), "Llanowar Elves untapped. Its mana is taken back.")
	assert_eq(_pool().total_of(Mtg.ManaColor.R), 1)
	assert_eq(_pool().total_of(Mtg.ManaColor.G), 0)


# -------------------------------------------------------- the refusals --

func test_spent_mana_is_refused_in_the_bars_red() -> void:
	var forest := _put(0, "Forest")
	var bears := _put(0, "Grizzly Bears")
	var growth := _give("Giant Growth")
	g.recalculate()
	screen._on_card_clicked(forest)
	assert_eq(g.cast_spell(0, growth, [TargetRef.card(bears)]), "", "control: the green paid")
	screen._refresh()
	screen._on_card_clicked(forest)
	assert_true(forest.tapped)
	assert_eq(_bar(), "That mana is spent.")
	assert_eq(screen._prompt_label.get_theme_color("font_color"), DuelScreen.WARNING, "in red")
	assert_true(screen._takeback.notes.is_empty(), "and the notes are forgotten")
	screen._on_card_clicked(forest)
	assert_eq(_bar(), "Forest is already tapped", "after that, the click is today's")


func test_a_land_played_in_between_is_too_late() -> void:
	var forest := _put(0, "Forest")
	var spare := _give("Forest")
	g.recalculate()
	screen._on_card_clicked(forest)
	screen._on_card_clicked(spare)
	assert_eq(spare.zone, Mtg.Zone.BATTLEFIELD, "control: the land drop")
	screen._on_card_clicked(forest)
	assert_true(forest.tapped)
	assert_eq(_pool().total(), 1)
	assert_eq(_bar(), "Too late: the game has moved on.")


func test_a_tap_that_did_more_than_add_mana_says_so() -> void:
	var city := _put(0, "City of Brass")
	g.recalculate()
	# The City's menu entry, as the ability menu taps it.
	screen._report(screen._tap_noted(0, city, 0))
	screen._flush_refresh()
	assert_true(city.tapped)
	assert_eq(g.stack.size(), 1, "control: its damage is on the chain")
	screen._on_card_clicked(city)
	assert_true(city.tapped)
	assert_eq(_bar(), "City of Brass stays tapped: tapping it did more than add mana.")


func test_a_forest_wearing_wild_growth_says_why_it_stays() -> void:
	var forest := _put(0, "Forest")
	var growth := _put(0, "Wild Growth")
	growth.attached_to = forest.id
	forest.attachments.append(growth.id)
	g.recalculate()
	screen._on_card_clicked(forest)
	assert_eq(_pool().total(), 2, "control: Wild Growth's green")
	screen._on_card_clicked(forest)
	assert_true(forest.tapped)
	assert_eq(_pool().total(), 2)
	assert_eq(_bar(), "Forest stays tapped: tapping it did more than add mana.")


func test_a_card_with_an_ability_of_its_own_keeps_its_menu() -> void:
	var factory := _put(0, "Mishra's Factory")
	g.recalculate()
	screen._report(screen._tap_noted(0, factory, 0))
	screen._flush_refresh()
	assert_true(factory.tapped, "control: tapped for mana from its menu")
	assert_eq(screen._takeback.offers(g, 0), [factory.id], "control: the tap could go back")
	screen._on_card_clicked(factory)
	assert_true(factory.tapped, "the click opens its menu, as always: no take-back")
	assert_true(screen._ability_menu.visible)
	screen._ability_menu.hide()
	assert_eq(_pool().total(), 1)


func test_a_tap_that_first_asked_a_question_stands_in_todays_words() -> void:
	# Fellwar Stone with two colors on offer, tapped with no color named, asks
	# which; the engine finishes the tap when the answer comes, and that tap
	# is not noted. (A click names it on the menu: the test after this one.)
	var stone := _put(0, "Fellwar Stone")
	_put(1, "Swamp")
	_put(1, "Mountain")
	g.recalculate()
	screen._report(screen._tap_noted(0, stone))
	assert_not_null(g.awaiting_choice, "control: it asks the color")
	if g.awaiting_choice == null:
		return
	screen._on_choice_option(0)
	assert_true(stone.tapped, "control: tapped once answered")
	assert_eq(_pool().total(), 1)
	assert_true(screen._takeback.offers(g, 0).is_empty(), "nothing is offered back")
	screen._on_card_clicked(stone)
	assert_true(stone.tapped)
	assert_eq(_pool().total(), 1)
	assert_eq(_bar(), "Fellwar Stone is already tapped")


func test_a_color_picked_on_the_menu_can_be_taken_back() -> void:
	# Issue #69: the color is a line of the menu, so the tap asks nothing.
	var stone := _put(0, "Fellwar Stone")
	_put(1, "Swamp")
	_put(1, "Mountain")
	g.recalculate()
	screen._on_card_clicked(stone)
	assert_true(screen._ability_menu.visible)
	screen._on_ability_chosen(DuelScreen.COLOR_LINE_ID + Mtg.ManaColor.R)
	screen._ability_menu.hide()
	assert_true(stone.tapped)
	assert_eq(_pool().amount_of(Mtg.ManaColor.R), 1)
	screen._on_card_clicked(stone)
	assert_false(stone.tapped, "and back")
	assert_eq(_pool().total(), 0)


# -------------------------------------- C: Cancel gives a cast's taps back --

func _six_forests() -> Array:
	var lands: Array = []
	for i in 6:
		lands.append(_put(0, "Forest"))
	return lands


func test_cancel_gives_back_the_lands_tapped_for_the_canceled_spell() -> void:
	var lands := _six_forests()
	var wurm := _give("Craw Wurm")
	g.recalculate()
	screen._on_card_clicked(wurm)
	assert_eq(screen.mode, DuelScreen.Mode.PAYING, "control: the cast waits for its mana")
	screen._on_card_clicked(lands[0])
	screen._on_card_clicked(lands[1])
	assert_eq(_bar(), "CASTING: Craw Wurm, Tap {4}")
	screen._on_escape()
	assert_eq(screen.mode, DuelScreen.Mode.NORMAL)
	assert_eq(wurm.zone, Mtg.Zone.HAND, "the spell is back in hand, as always")
	assert_false(lands[0].tapped)
	assert_false(lands[1].tapped)
	assert_eq(_pool().total(), 0)
	assert_eq(_bar(), "Canceled. The mana you tapped for it is taken back.")
	assert_false(g.announcement_open(0), "and the announcement is closed")


func test_cancel_leaves_the_lands_tapped_before_the_spell() -> void:
	var lands := _six_forests()
	var wurm := _give("Craw Wurm")
	g.recalculate()
	screen._on_card_clicked(lands[0])
	screen._on_card_clicked(wurm)
	assert_eq(screen.mode, DuelScreen.Mode.PAYING)
	screen._on_card_clicked(lands[1])
	screen._on_cancel()
	assert_false(lands[1].tapped, "the one tapped for the spell goes back")
	assert_true(lands[0].tapped, "the one tapped before it stays")
	assert_eq(_pool().total(), 1)
	screen._on_card_clicked(lands[0])
	assert_false(lands[0].tapped, "a click takes that one back")
	assert_eq(_pool().total(), 0)


func test_a_land_tapped_for_a_waiting_spell_goes_back_on_a_click() -> void:
	var lands := _six_forests()
	var wurm := _give("Craw Wurm")
	g.recalculate()
	screen._on_card_clicked(wurm)
	screen._on_card_clicked(lands[0])
	screen._on_card_clicked(lands[1])
	assert_eq(_bar(), "CASTING: Craw Wurm, Tap {4}")
	screen._on_card_clicked(lands[1])
	assert_false(lands[1].tapped)
	assert_eq(screen.mode, DuelScreen.Mode.PAYING, "the spell still waits")
	assert_eq(screen._pending_card, wurm)
	assert_eq(_pool().total(), 1)
	for land in lands:
		if not land.tapped:
			screen._on_card_clicked(land)
	assert_eq(g.stack.size(), 1, "and is cast once its mana is there")
	assert_eq(_pool().total(), 0)


func test_a_cast_paid_by_hand_gives_its_taps_back_too() -> void:
	Settings.set_value(BY_HAND, true)
	var lands := _six_forests()
	var wurm := _give("Craw Wurm")
	g.recalculate()
	screen._on_card_clicked(wurm)
	assert_eq(screen.mode, DuelScreen.Mode.PAYING)
	screen._on_card_clicked(lands[0])
	screen._on_card_clicked(lands[1])
	screen._on_card_clicked(lands[1])
	assert_false(lands[1].tapped, "a click takes one back while the mana is set aside")
	assert_eq(_pool().total(), 1)
	screen._on_escape()
	assert_false(lands[0].tapped, "and Cancel the other")
	assert_eq(_pool().total(), 0)
	assert_true(_pool()._restricted.is_empty(), "no set-aside bucket left behind")


func test_a_card_with_its_own_ability_goes_back_with_a_canceled_spell() -> void:
	var factory := _put(0, "Mishra's Factory")
	for i in 5:
		_put(0, "Forest")
	var wurm := _give("Craw Wurm")
	g.recalculate()
	screen._on_card_clicked(wurm)
	assert_eq(screen.mode, DuelScreen.Mode.PAYING)
	screen._on_card_clicked(factory)
	assert_true(factory.tapped, "control: only mana comes out of a card while a spell waits")
	screen._on_card_clicked(factory)
	assert_false(factory.tapped, "there a click takes its tap back")
	screen._on_card_clicked(factory)
	screen._on_escape()
	assert_false(factory.tapped, "and Cancel gives it back with the spell")
	assert_eq(_pool().total(), 0)


func test_a_new_duel_begins_with_nothing_to_take_back() -> void:
	var forest := _put(0, "Forest")
	g.recalculate()
	screen._on_card_clicked(forest)
	assert_false(screen._takeback.notes.is_empty(), "control: a tap noted")
	var again := await _table()
	assert_true(again._takeback.notes.is_empty())


# ----------------------------------------------- THE SWITCH OFF IS TODAY --

func test_switch_off_the_second_click_answers_as_it_always_did() -> void:
	Settings.set_value(KEY, false)
	var forest := _put(0, "Forest")
	g.recalculate()
	screen._on_card_clicked(forest)
	screen._on_card_clicked(forest)
	assert_true(forest.tapped)
	assert_eq(_pool().total(), 1)
	assert_eq(_bar(), "Forest is already tapped")
	assert_true(screen._takeback.notes.is_empty(), "and nothing is noted")
	assert_true(screen._takeback.stood.is_empty())


func test_switch_off_cancel_leaves_the_mana_as_in_1997() -> void:
	Settings.set_value(KEY, false)
	var lands := _six_forests()
	var wurm := _give("Craw Wurm")
	g.recalculate()
	screen._on_card_clicked(wurm)
	screen._on_card_clicked(lands[0])
	screen._on_card_clicked(lands[1])
	screen._on_escape()
	assert_true(lands[0].tapped)
	assert_true(lands[1].tapped)
	assert_eq(_pool().total(), 2, "the mana stays in the pool")
	assert_ne(_bar(), "Canceled. The mana you tapped for it is taken back.")


func test_the_switch_unset_is_off() -> void:
	Settings.clear_value(KEY)
	assert_false(Settings.take_back_mana(), "off unless chosen")
	assert_eq(KEY, "take_back_mana")
	assert_false(screen._takeback_on())


## The same seeded duel played three ways — the switch off; on and never
## used; on, with a slip taken back before each real tap and a canceled
## spell — and its log, its random stream and its table compared.
func _play(use: int) -> Dictionary:
	Settings.set_value(KEY, use > 0)
	screen = await _table(424243)
	var lands: Array = []
	for i in 6:
		lands.append(_put(0, "Forest"))
	var bears := _give("Grizzly Bears")
	var wurm := _give("Craw Wurm")
	var growth := _give("Giant Growth")
	g.recalculate()
	screen._refresh()
	if use == 2:
		# A slip and its repair; a spell begun, paid in part and canceled.
		screen._on_card_clicked(lands[5])
		screen._on_card_clicked(lands[5])
		screen._on_card_clicked(wurm)
		screen._on_card_clicked(lands[4])
		screen._on_card_clicked(lands[3])
		screen._on_escape()
	screen._on_card_clicked(bears)
	screen._on_card_clicked(lands[0])
	screen._on_card_clicked(lands[1])
	assert_eq(g.stack.size(), 1, "control: the Bears are cast")
	screen._on_card_clicked(lands[2])
	g.cast_spell(0, growth, [TargetRef.card(_put(1, "Hill Giant"))])
	screen._refresh()
	var tapped: Array = []
	for land in lands:
		tapped.append(land.tapped)
	return {"log": "\n".join(g.log_lines), "rng": g.rng.state, "tapped": tapped,
		"pool": _pool().total(), "stack": g.stack.size(), "life": [g.players[0].life, g.players[1].life],
		"hand": g.players[0].hand.size()}


func test_a_seeded_duels_log_is_the_same_off_on_and_with_taps_taken_back() -> void:
	var off := await _play(0)
	var on := await _play(1)
	var used := await _play(2)
	assert_gt(String(off["log"]).length(), 40, "control: the duel wrote a log")
	assert_string_contains(String(off["log"]), "Grizzly Bears")
	assert_eq(on, off, "on and unused: the same duel, byte for byte")
	assert_eq(used, off, "a take-back leaves no trace in the log, the stream or the table")
