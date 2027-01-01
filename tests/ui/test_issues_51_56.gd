extends GutTest
## GitHub issues #51 to #56 (one reporter, 2027-01-01), each as the kind of
## mistake it was:
##
## - #51, #52: THE FRAME ASKS THE ENGINE. A mana source is lit while a cast
##   waits for its mana exactly when a click on it would be taken — a hasty
##   Birds of Paradise is, an Apprentice Wizard with no {U} anywhere is not
##   — and a mana ability that costs mana is lit in a main phase as well,
##   and its click pays that cost from the untapped sources.
## - #53: A DECLARATION HELD ON A QUESTION IS NOT A FINISHED ONE. "Pay for
##   attacker?" left the table in an empty lineup nothing could leave; and
##   the Islands a Leviathan eats are the player's choice.
## - #54: WHAT IS DRAWN ON TOP TAKES THE CLICK, and a look a question
##   already showed is not shown again.
## - #55: A TAP CAN GO BACK AFTER THE COMPUTER PASSED, on a card that has an
##   ability of its own too, and the duel waits for it.
## - #56: A STEP THAT ALONE ADMITS AN ABILITY IS HELD FOR IT.

var screen: DuelScreen
var g: MtgGame
var viewport: SubViewport
var _id := 970000
var _saved := {}
const KEYS := [Settings.TAKE_BACK_MANA, PhaseStops.SETTING_KEY, Settings.CHOOSE_MANA]


func before_each() -> void:
	CardPacks.set_enabled_many(CardPacks.available_ids(), true)
	CardRegistry.ensure_loaded()
	for key in KEYS:
		_saved[key] = Settings.get_value(key, null) if Settings.has_value(key) else null
		Settings.clear_value(key)
	Settings.set_value(Settings.TAKE_BACK_MANA, true)
	var config := DuelConfig.hotseat_default()
	config.pilots = [null, AiProfile.wizard()]
	config.pace = 0.0
	viewport = SubViewport.new()
	viewport.size = Vector2i(1280, 800)
	add_child_autofree(viewport)
	screen = load("res://game/duel/duel_screen.tscn").instantiate()
	screen.config = config
	viewport.add_child(screen)
	await get_tree().process_frame
	screen.stops.clear_all()
	g = screen.game


func after_each() -> void:
	for key in _saved:
		if _saved[key] == null: Settings.clear_value(key)
		else: Settings.set_value(key, _saved[key])
	CardPacks.set_enabled_many(CardPacks.available_ids(), false)


## A clean table in [param step] of [param active]'s turn; the computer
## never moves by itself and the automatic pass rests.
func _window(active: int, step: int, prio := 0) -> void:
	g._probing = true
	g.active_player = active
	g._enter_step(Mtg.STEP_ORDER.find(step))
	g.awaiting_attackers = false
	g.awaiting_blockers = false
	g.priority_player = prio
	g._passes = 0 if active == prio else 1
	g.stack.clear()
	g._waiting_triggers.clear()
	for p in g.players:
		p.battlefield.clear()
		p.hand.clear()
		p.graveyard.clear()
		p.mana_pool.clear()
	g.combat.attackers.clear()
	g._battlefield_order.clear()
	g._battlefield_dirty = true
	g.recalculate()
	g._probing = false
	screen.mode = DuelScreen.Mode.NORMAL
	screen._ai_pending = true
	screen._rested_at = screen._phase_key()


func _card(n: String, seat: int) -> CardInstance:
	var inst := CardInstance.new(CardRegistry.get_card(n), _id, seat)
	_id += 1
	g._instances[inst.id] = inst
	return inst


func _put(n: String, seat := 0, sick := false) -> CardInstance:
	var inst := _card(n, seat)
	g._probing = true
	g._put_on_battlefield(inst, seat, null)
	inst.summoning_sick = sick
	g.recalculate()
	g._probing = false
	return inst


func _in(zone: int, n: String, seat := 0) -> CardInstance:
	var inst := _card(n, seat)
	inst.zone = zone
	(g.players[seat].hand if zone == Mtg.Zone.HAND else g.players[seat].graveyard).append(inst)
	return inst


func _lit(inst: CardInstance) -> bool:
	return screen._highlight_for(inst) == MiniCard.Highlight.OPTIONAL


func _bar() -> String:
	return screen._prompt_label.text


func _click_at(at: Vector2) -> void:
	var motion := InputEventMouseMotion.new()
	motion.position = at
	motion.global_position = at
	viewport.push_input(motion, true)
	for pressed in [true, false]:
		var ev := InputEventMouseButton.new()
		ev.button_index = MOUSE_BUTTON_LEFT
		ev.pressed = pressed
		ev.position = at
		ev.global_position = at
		viewport.push_input(ev, true)


# ------------------------------------------------------------- #51, #52 --

func test_a_hasty_creature_is_lit_while_a_spell_waits_for_mana() -> void:
	_window(0, Mtg.Step.MAIN1)
	var fervor := _put("Fervor")
	var birds := _put("Birds of Paradise", 0, true)
	_put("Forest")
	var bears := _in(Mtg.Zone.HAND, "Grizzly Bears")
	screen._on_card_clicked(bears)
	assert_eq(screen.mode, DuelScreen.Mode.PAYING, "the Bears wait for their mana")
	assert_true(_lit(birds), "haste: the Birds can pay, and say so")
	assert_eq(fervor.zone, Mtg.Zone.BATTLEFIELD)
	screen._on_card_clicked(birds)
	assert_true(birds.tapped, "and the click is taken")


func test_a_sick_creature_without_haste_stays_dark() -> void:
	_window(0, Mtg.Step.MAIN1)
	var birds := _put("Birds of Paradise", 0, true)
	_put("Forest")
	_put("Forest")
	screen._on_card_clicked(_in(Mtg.Zone.HAND, "Grizzly Bears"))
	assert_eq(screen.mode, DuelScreen.Mode.PAYING)
	assert_false(_lit(birds))


func test_the_frame_and_the_click_agree_on_every_mana_source() -> void:
	# What is lit is taken; what is dark is refused.
	_window(0, Mtg.Step.MAIN1)
	var table := [_put("Apprentice Wizard"), _put("Llanowar Elves", 0, true), _put("Llanowar Elves"),
		_put("Mountain"), _put("Sol Ring"), _put("Mountain")]
	table[5].tapped = true
	screen._on_card_clicked(_in(Mtg.Zone.HAND, "Hurloon Minotaur"))
	if screen.mode != DuelScreen.Mode.PAYING:
		# {1}{R}{R} is out of reach of one Mountain: a cheaper red card.
		screen._on_cancel()
		screen._on_card_clicked(_in(Mtg.Zone.HAND, "Gray Ogre"))
	assert_eq(screen.mode, DuelScreen.Mode.PAYING)
	var lit := table.map(_lit)
	assert_eq(lit, [false, false, true, true, true, false],
		"no {U} for the Wizard, a sick Elf, a well one, a Mountain, a Sol Ring, a tapped Mountain")
	# A Celestial Prism turns two of them into the {U}: both light.
	var prism := _put("Celestial Prism")
	screen._refresh()
	assert_true(_lit(prism))
	assert_true(_lit(table[0]), "and the Wizard, through the Prism")


func test_an_apprentice_wizard_taps_an_island_for_itself() -> void:
	_window(0, Mtg.Step.MAIN1)
	var wizard := _put("Apprentice Wizard")
	var islands := [_put("Island"), _put("Island")]
	screen._refresh()
	assert_true(_lit(wizard), "two open Islands: the Wizard can be used")
	screen._on_card_clicked(wizard)
	assert_true(wizard.tapped, "one click is enough")
	assert_eq(islands.filter(func(i: CardInstance) -> bool: return i.tapped).size(), 1, "one Island paid for it")
	assert_eq(g.players[0].mana_pool.total(), 3, "{C}{C}{C}")
	screen._refresh()
	assert_false(_lit(wizard))


func test_by_hand_the_bar_says_what_the_wizard_wants_first() -> void:
	Settings.set_value(Settings.CHOOSE_MANA, true)
	_window(0, Mtg.Step.MAIN1)
	var wizard := _put("Apprentice Wizard")
	var island := _put("Island")
	screen._on_card_clicked(wizard)
	assert_false(wizard.tapped)
	assert_false(island.tapped, "the Island is the player's to pick")
	assert_string_contains(_bar(), "{U}")
	screen._on_card_clicked(island)
	screen._on_card_clicked(wizard)
	assert_true(wizard.tapped)
	assert_eq(g.players[0].mana_pool.total(), 3)


func test_the_auto_tap_runs_the_wizard() -> void:
	_window(0, Mtg.Step.MAIN1)
	_put("Apprentice Wizard")
	_put("Island")
	assert_true(g.can_afford_cost(0, ManaCost.parse("{3}")), "an Island and the Wizard are three colorless")
	assert_false(g.can_afford_cost(0, ManaCost.parse("{2}{U}")), "and never three with the {U} spent")
	_window(0, Mtg.Step.MAIN1)
	_put("Fire Sprites")
	_put("Forest")
	assert_true(g.can_afford_cost(0, ManaCost.parse("{R}")), "Fire Sprites turn green into red")


# ------------------------------------------------------------------ #53 --

func _attack_with(names: Array) -> Array:
	var out: Array = []
	for n in names:
		var inst := _put(n)
		inst.tapped = false
		out.append(inst)
	g.awaiting_attackers = true
	screen._refresh()
	for inst in out:
		screen._on_card_clicked(inst)
	return out


func test_the_lineup_waits_for_the_answer_and_is_left_behind_it() -> void:
	_window(0, Mtg.Step.DECLARE_ATTACKERS)
	var islands := [_put("Island"), _put("Island"), _put("Island")]
	islands[2].tapped = true
	var leviathan: CardInstance = _attack_with(["Leviathan"])[0]
	screen._on_confirm()
	assert_not_null(g.awaiting_choice, "Pay for attacker?")
	assert_eq(screen.mode, DuelScreen.Mode.ATTACKERS)
	assert_eq(screen._selected_attackers, [leviathan.id], "the lineup stands as it was made")
	screen._on_choice_option(0)
	# WHICH Islands is asked, one at a time, before anything is paid.
	assert_eq(g.awaiting_choice.kind, PlayerChoice.Kind.CARD)
	assert_string_contains(g.awaiting_choice.prompt, "(1/2)")
	assert_eq(g.players[0].battlefield.filter(func(i: CardInstance) -> bool: return i.is_land()).size(), 3, "nothing is gone yet")
	assert_eq(DuelScreen.choice_options(g.awaiting_choice).filter(func(line: String) -> bool:
		return line.ends_with(DuelScreen.TAPPED_NOTE)).size(), 1, "the tapped Island says so")
	var wanted: Array = [islands[2], islands[0]]
	for island in wanted:
		screen._on_choice_option(g.awaiting_choice.candidates.find(island))
	assert_null(g.awaiting_choice)
	assert_true(g.combat.attackers.has(leviathan.id), "the attack is declared")
	assert_eq(g.players[0].battlefield.filter(func(i: CardInstance) -> bool: return i.is_land()), [islands[1]], "the two named are gone")
	assert_eq(screen.mode, DuelScreen.Mode.NORMAL, "and the lineup is behind us")
	screen._refresh()
	assert_eq(screen.mode, DuelScreen.Mode.NORMAL)


func test_a_no_keeps_the_creature_home_and_the_duel_going() -> void:
	_window(0, Mtg.Step.DECLARE_ATTACKERS)
	for i in 3: _put("Island")
	_attack_with(["Leviathan"])
	screen._on_confirm()
	screen._on_choice_option(1)
	for i in 3: await get_tree().process_frame
	assert_null(g.awaiting_choice)
	assert_false(g.awaiting_attackers)
	assert_ne(screen.mode, DuelScreen.Mode.ATTACKERS)


func test_every_attack_cost_leaves_the_lineup_behind() -> void:
	for tax in ["Propaganda", "Koskun Falls", "Brainwash"]:
		_window(0, Mtg.Step.DECLARE_ATTACKERS)
		for i in 4: _put("Mountain")
		var bears := _put("Grizzly Bears")
		if tax == "Brainwash":
			var aura := _put(tax, 1)
			aura.attached_to = bears.id
			g.recalculate()
		else:
			_put(tax, 1)
		g.awaiting_attackers = true
		screen._refresh()
		screen._on_card_clicked(bears)
		screen._on_confirm()
		assert_not_null(g.awaiting_choice, "%s asks (%s)" % [tax, _bar()])
		if g.awaiting_choice != null:
			screen._on_choice_option(0)
		assert_true(g.combat.attackers.has(bears.id), "%s: paid and attacking" % tax)
		assert_eq(screen.mode, DuelScreen.Mode.NORMAL, tax)


func test_a_block_held_on_its_price_is_left_behind_it_too() -> void:
	_window(1, Mtg.Step.DECLARE_BLOCKERS)
	var giant := _put("Hill Giant", 1)
	var hipparion := _put("Hipparion")
	_put("Plains")
	g.combat.attackers[giant.id] = true
	giant.tapped = true
	g.recalculate()
	g.awaiting_blockers = true
	screen._refresh()
	assert_eq(screen.mode, DuelScreen.Mode.BLOCKERS)
	screen._on_card_clicked(hipparion)
	screen._on_card_clicked(giant)
	screen._on_confirm()
	assert_not_null(g.awaiting_choice, "Pay for blocker? (%s)" % _bar())
	assert_eq(screen.mode, DuelScreen.Mode.BLOCKERS, "the blocks stand under the question")
	if g.awaiting_choice != null:
		screen._on_choice_option(0)
	assert_false(g.awaiting_blockers)
	assert_eq(screen.mode, DuelScreen.Mode.NORMAL)


func test_two_leviathans_owe_four_islands() -> void:
	_window(0, Mtg.Step.DECLARE_ATTACKERS)
	for i in 3: _put("Island")
	_attack_with(["Leviathan", "Leviathan"])
	screen._on_confirm()
	var asked := 0
	while g.awaiting_choice != null and asked < 8:
		asked += 1
		screen._on_choice_option(0)
	assert_eq(g.combat.attackers.size(), 1, "three Islands send one")
	assert_eq(g.players[0].battlefield.filter(func(i: CardInstance) -> bool: return i.is_land()).size(), 1)
	assert_eq(screen.mode, DuelScreen.Mode.NORMAL)


# ------------------------------------------------------------------ #54 --

func _ask(cards: Array, information: Array = []) -> void:
	var choice := PlayerChoice.new(PlayerChoice.Kind.CARD, 0, "Choose the next card from the top")
	choice.source = "Mirri's Guile"
	choice.candidates.assign(cards)
	choice.information = information
	g.awaiting_choice = choice
	screen._build_choice_overlay(choice)   # a headless run opens none by itself
	screen._refresh()


func test_revealed_information_over_a_question_takes_its_own_click() -> void:
	_window(0, Mtg.Step.UPKEEP)
	screen._show_reveal(0, "Top three cards", ["Forest", "Island"])
	_ask([_put("Forest"), _put("Island")])
	await get_tree().process_frame
	await get_tree().process_frame
	assert_true(screen.reveal_window_open(), "control: the look is up")
	assert_not_null(screen._choice_overlay, "control: and the question")
	var ok: Control = screen._reveal_window.find_children("*", "BaseButton", true, false).back()
	_click_at(ok.get_global_rect().get_center())
	await get_tree().process_frame
	assert_false(screen.reveal_window_open(), "its OK closes it")
	assert_not_null(g.awaiting_choice, "and answered nothing beneath")
	g.awaiting_choice = null


func test_return_answers_the_revealed_information_and_not_the_question() -> void:
	_window(0, Mtg.Step.UPKEEP)
	screen._show_reveal(0, "Top three cards", ["Forest", "Island"])
	_ask([_put("Forest"), _put("Island")])
	for i in 2: await get_tree().process_frame
	var held := viewport.gui_get_focus_owner()
	assert_true(held != null and screen._reveal_window.is_ancestor_of(held), "its OK holds the keys")
	for pressed in [true, false]:
		var ev := InputEventKey.new()
		ev.keycode = KEY_ENTER
		ev.physical_keycode = KEY_ENTER
		ev.pressed = pressed
		viewport.push_input(ev, true)
	await get_tree().process_frame
	assert_false(screen.reveal_window_open(), "Return closes it")
	assert_not_null(g.awaiting_choice, "and the question still waits")
	g.awaiting_choice = null


func test_whatever_is_drawn_over_a_question_is_over_it_for_the_pointer() -> void:
	_window(0, Mtg.Step.UPKEEP)
	screen._show_reveal(0, "Top three cards", ["Forest"])
	_ask([_put("Forest"), _put("Island")])
	var scrim := screen._choice_overlay
	for child in screen.get_children():
		var window := child as Control
		if window == null or window == scrim or not window.visible or window.is_queued_for_deletion() \
				or window.mouse_filter == Control.MOUSE_FILTER_IGNORE:
			continue
		if window.z_index > scrim.z_index:
			assert_gt(window.get_index(), scrim.get_index(), "%s is drawn over the question" % window.name)
	g.awaiting_choice = null


func test_a_look_the_question_showed_is_not_shown_again() -> void:
	_window(0, Mtg.Step.UPKEEP)
	var library := g.players[0].library
	library.clear()
	for n in ["Forest", "Island", "Mountain", "Plains"]:
		var card := _card(n, 0)
		card.zone = Mtg.Zone.LIBRARY
		library.append(card)
	var guile := _put("Mirri's Guile")
	g.dispatch_event(Mtg.EventType.UPKEEP_START, {"player": 0})
	g.check_state_based_actions()
	assert_eq(g.stack.size(), 1, "the Guile's trigger waits")
	g.pass_priority(g.priority_player)
	g.pass_priority(g.priority_player)
	screen._refresh()
	var asked := 0
	while g.awaiting_choice != null and asked < 8:
		asked += 1
		screen._on_choice_option(0)
		assert_false(screen.reveal_window_open(), "no second look after answer %d" % asked)
	assert_gt(asked, 1, "control: the look and the order were asked")
	assert_false(screen.reveal_window_open())
	assert_eq(guile.zone, Mtg.Zone.BATTLEFIELD)
	# A look no question showed is still shown.
	g.reveal_information(0, "Something new", ["Forest"])
	assert_true(screen.reveal_window_open())


# ------------------------------------------------------------------ #55 --

func _attacked_by_the_computer() -> void:
	_window(1, Mtg.Step.DECLARE_ATTACKERS, 1)
	var tortoise := _put("Giant Tortoise", 1)
	g.combat.attackers[tortoise.id] = true
	tortoise.tapped = true


func test_a_tap_goes_back_after_the_computer_passed() -> void:
	_attacked_by_the_computer()
	var elves := _put("Llanowar Elves")
	_put("Forest")
	screen._refresh()
	screen._on_card_clicked(elves)
	assert_true(elves.tapped)
	assert_ok(g.pass_priority(1))
	assert_eq(g.priority_player, 0)
	screen._rested_at = []
	assert_false(screen._auto_pass_applies(), "the duel waits while the tap can go back")
	screen._rested_at = screen._phase_key()
	screen._on_card_clicked(elves)
	assert_false(elves.tapped, "and back it goes")
	assert_eq(g.players[0].mana_pool.total(), 0)
	# The computer passed on a table that showed that mana: it is asked again.
	assert_ok(g.pass_priority(0))
	assert_eq(g.priority_player, 1)
	assert_eq(g.current_step(), Mtg.Step.DECLARE_ATTACKERS)


func test_a_tap_made_after_the_pass_asks_nobody_again() -> void:
	_attacked_by_the_computer()
	var elves := _put("Llanowar Elves")
	assert_ok(g.pass_priority(1))
	screen._refresh()
	screen._on_card_clicked(elves)
	screen._on_card_clicked(elves)
	assert_false(elves.tapped)
	assert_ok(g.pass_priority(0))
	assert_ne(g.current_step(), Mtg.Step.DECLARE_ATTACKERS, "both have passed: the step is over")


func test_anything_more_than_a_pass_still_stands() -> void:
	_attacked_by_the_computer()
	var elves := _put("Llanowar Elves")
	_put("Forest", 1)
	screen._refresh()
	screen._on_card_clicked(elves)
	g.adjust_life(1, -1)
	g.pass_priority(1)
	screen._refresh()
	screen._on_card_clicked(elves)
	assert_true(elves.tapped)


func test_a_card_with_a_dead_ability_of_its_own_goes_back_by_a_click() -> void:
	_window(0, Mtg.Step.MAIN1)
	var hollow := _put("Yavimaya Hollow")
	_put("Forest")
	_put("Grizzly Bears")
	assert_eq(screen._tap_noted(0, hollow, 0), "")
	screen._on_card_clicked(hollow)
	assert_false(hollow.tapped, "its other ability wants {T} too: nothing to offer")


func test_a_card_with_a_live_ability_offers_the_way_back_in_its_menu() -> void:
	_window(0, Mtg.Step.MAIN1)
	var factory := _put("Mishra's Factory")
	_put("Mountain")
	assert_eq(screen._tap_noted(0, factory, 0), "")
	screen._on_card_clicked(factory)
	assert_true(factory.tapped, "the click is the menu's")
	var at := screen._ability_menu.get_item_index(DuelScreen.TAKEBACK_LINE_ID)
	assert_gt(at, -1, "and its last line takes the tap back")
	screen._ability_menu.hide()
	screen._on_ability_chosen(DuelScreen.TAKEBACK_LINE_ID)
	assert_false(factory.tapped)
	assert_eq(g.players[0].mana_pool.total(), 0)
	# Untapped there is nothing to take back, and no such line.
	screen._open_ability_menu(factory)
	assert_eq(screen._ability_menu.get_item_index(DuelScreen.TAKEBACK_LINE_ID), -1)
	screen._ability_menu.hide()


func test_mana_drawn_by_hand_ends_a_standing_order() -> void:
	_attacked_by_the_computer()
	var elves := _put("Llanowar Elves")
	screen._arm_advance(DuelScreen.Advance.DONE)
	screen._on_card_clicked(elves)
	assert_true(elves.tapped)
	assert_eq(screen._advance_mode, DuelScreen.Advance.NONE)


# ------------------------------------------------------------------ #56 --

## Does the duel stop by itself here?
func _holds() -> bool:
	screen._rested_at = []
	var holds := not screen._auto_pass_applies()
	screen._rested_at = screen._phase_key()
	return holds


func test_an_upkeep_ability_holds_the_upkeep_when_it_can_be_paid() -> void:
	_window(0, Mtg.Step.UPKEEP)
	var hydra := _put("Rock Hydra")
	g.add_counters(hydra, "+1/+1", 3)
	for i in 2: _put("Mountain")
	assert_false(_holds(), "two Mountains: {R}{R}{R} is out of reach")
	_put("Mountain")
	assert_true(_holds(), "three: the head can grow")
	g._enter_step(Mtg.STEP_ORDER.find(Mtg.Step.DRAW))
	g.priority_player = 0
	assert_false(_holds(), "the draw step is no moment for it")


func test_nothing_is_held_for_what_would_do_nothing() -> void:
	_window(0, Mtg.Step.UPKEEP)
	var colossus := _put("Colossus of Sardia")
	for i in 9: _put("Mountain")
	assert_false(_holds(), "an untapped Colossus")
	colossus.tapped = true
	assert_true(_holds(), "a tapped one")
	_window(0, Mtg.Step.UPKEEP)
	var beast := _put("Clockwork Beast")
	beast.counters["+1/+0"] = 7
	var mountain := _put("Mountain")
	assert_false(_holds(), "a Beast still wound")
	beast.counters["+1/+0"] = 5
	assert_true(_holds(), "a Beast run down")
	mountain.tapped = true
	assert_false(_holds(), "and no mana to wind it with")


func test_the_graveyard_and_the_draw_step_count_too() -> void:
	_window(0, Mtg.Step.UPKEEP)
	_in(Mtg.Zone.GRAVEYARD, "Hammer of Bogardan")
	for i in 5: _put("Mountain")
	assert_true(_holds(), "a Hammer that can come back")
	_window(0, Mtg.Step.DRAW)
	_put("Well of Knowledge", 1)
	for i in 2: _put("Mountain")
	assert_true(_holds(), "the opponent's Well is open to any player in their draw step")


func test_an_instant_of_one_step_holds_it() -> void:
	_window(1, Mtg.Step.UPKEEP)
	_in(Mtg.Zone.HAND, "Festival")
	assert_false(_holds(), "no Plains")
	_put("Plains")
	assert_true(_holds(), "Festival, in the opponent's upkeep")
	_window(1, Mtg.Step.COMBAT_BEGIN)
	_in(Mtg.Zone.HAND, "Siren's Call")
	_put("Island")
	_put("Grizzly Bears", 1)
	assert_true(_holds(), "Siren's Call, the last step before they attack")
	_window(1, Mtg.Step.MAIN1)
	_in(Mtg.Zone.HAND, "Siren's Call")
	_put("Island")
	assert_false(_holds(), "and not each step before that")
	_window(0, Mtg.Step.END)
	_in(Mtg.Zone.HAND, "Necrologia")
	for i in 5: _put("Swamp")
	assert_true(_holds(), "Necrologia, in your own end step")


func test_an_x_nobody_can_pay_holds_no_window() -> void:
	_window(1, Mtg.Step.END)
	_put("Crimson Hellkite")
	_put("Grizzly Bears", 1)
	assert_false(screen._could_respond(0), "no mana, no X")
	var mountain := _put("Mountain")
	assert_true(screen._could_respond(0), "one Mountain: X = 1")
	mountain.tapped = true
	assert_false(screen._could_respond(0))
	# An X that is what may be aimed at is a real one at nothing.
	_put("Island")
	_put("Gorilla Shaman")
	_put("Ornithopter", 1)
	assert_false(g.activation_idle(0, g.players[0].battlefield.back(), 0), "Gorilla Shaman at mana value 0")


func test_an_x_ability_holds_a_quiet_step_only_with_mana_floating() -> void:
	# "Crimson Hellkite makes an automatic stop at each step of the game."
	for step in [Mtg.Step.UPKEEP, Mtg.Step.DRAW, Mtg.Step.MAIN1, Mtg.Step.COMBAT_BEGIN]:
		for active in 2:
			_window(active, step)
			_put("Crimson Hellkite")
			_put("Grizzly Bears", 1)
			_put("Mountain")
			assert_false(_holds(), "%s of seat %d, a Mountain untapped" % [Mtg.step_name(step), active])
			g.players[0].mana_pool.add(Mtg.ManaColor.R, 1)
			assert_true(_holds(), "%s of seat %d, {R} floating" % [Mtg.step_name(step), active])
	# The windows a response is for still wait for it.
	_window(1, Mtg.Step.END)
	_put("Crimson Hellkite")
	_put("Grizzly Bears", 1)
	_put("Mountain")
	assert_true(_holds(), "the end of the opponent's turn")


func test_done_stops_where_the_step_is_all_there_is() -> void:
	_window(0, Mtg.Step.UPKEEP)
	_put("Rock Hydra")
	for i in 3: _put("Mountain")
	g.players[0].battlefield[0].counters["+1/+1"] = 3
	screen._rested_at = []
	screen._advance_mode = DuelScreen.Advance.DONE
	screen._advance_moved = true
	assert_ne(screen._advance_stop_reason(), "")
	# A Run to was told where to go.
	screen._advance_mode = DuelScreen.Advance.RUN_TO
	assert_eq(screen._advance_stop_reason(), "")
	screen._cancel_advance()


func assert_ok(refusal: String) -> void:
	assert_eq(refusal, "", "the engine takes it")
