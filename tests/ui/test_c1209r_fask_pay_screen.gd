extends GutTest
## THE COMBAT QUESTIONS ON THE DUEL SCREEN (campaign 2026-12-09 r, fask).
##
## R4: Done on a lineup with a taxed attacker puts "Pay for attacker?" to
## the player with the overlay's Yes / No, and the declaration is made with
## the answer; Options' `Choose mana by hand` (or Shift on Done) makes the
## seat name the mana that pays the tax.
## R1: the computer's attack into the player's two damage effects holds the
## combat damage step on "Which applies first ...", answered with the
## overlay's lines.
##
## The overlay is not built headless (DuelScreen._open_choice_overlay), so
## the held question is answered the way the overlay answers it —
## `DuelScreen._on_choice_option` — and read through `choice_question` /
## `choice_options`, which is what it shows.

var screen: DuelScreen
var _saved_stops: Variant = null
var _saved_by_hand: Variant = null
var _next_id := 951000


func before_each() -> void:
	CardPacks.set_enabled_many(CardPacks.available_ids(), true)
	CardRegistry.ensure_loaded()
	_saved_stops = Settings.get_value(PhaseStops.SETTING_KEY, null) \
		if Settings.has_value(PhaseStops.SETTING_KEY) else null
	_saved_by_hand = Settings.get_value(Settings.CHOOSE_MANA, null) \
		if Settings.has_value(Settings.CHOOSE_MANA) else null
	Settings.set_value(Settings.CHOOSE_MANA, false)
	var config := DuelConfig.hotseat_default()
	config.pilots = [null, AiProfile.wizard()]   # seat 1 is the computer
	config.pace = 0.0
	screen = load("res://game/duel/duel_screen.tscn").instantiate()
	screen.config = config
	add_child_autofree(screen)
	await get_tree().process_frame
	screen.stops.clear_all()


func after_each() -> void:
	CardPacks.set_enabled_many(CardPacks.available_ids(), false)
	if _saved_stops == null:
		Settings.clear_value(PhaseStops.SETTING_KEY)
	else:
		Settings.set_value(PhaseStops.SETTING_KEY, _saved_stops)
	if _saved_by_hand == null:
		Settings.clear_value(Settings.CHOOSE_MANA)
	else:
		Settings.set_value(Settings.CHOOSE_MANA, _saved_by_hand)


func _window(active: int, step: int) -> MtgGame:
	var g: MtgGame = screen.game
	g._probing = true
	g.active_player = active
	g._enter_step(Mtg.STEP_ORDER.find(step))
	g.awaiting_attackers = false
	g.awaiting_blockers = false
	g.priority_player = active
	g._passes = 0
	g.stack.clear()
	for p in g.players:
		p.battlefield.clear()
		p.hand.clear()
		p.mana_pool.clear()
	g._probing = false
	screen.mode = DuelScreen.Mode.NORMAL
	screen._ai_pending = true    # the computer's beat waits on the test
	return g


func _summon(card_name: String, seat: int, host: CardInstance = null) -> CardInstance:
	var g: MtgGame = screen.game
	var data := CardRegistry.get_card(card_name)
	assert_not_null(data, "%s is in the pool" % card_name)
	var inst := CardInstance.new(data, _next_id, seat)
	_next_id += 1
	g._probing = true
	g._instances[inst.id] = inst
	g._put_on_battlefield(inst, seat, host)
	inst.summoning_sick = false
	g.recalculate()
	g._probing = false
	return inst


## The player's Brainwashed Grizzly Bears and four different lands, in the
## declare-attackers step with the lineup pencilled in.
func _taxed_lineup() -> Dictionary:
	var g := _window(0, Mtg.Step.DECLARE_ATTACKERS)
	var bears := _summon("Grizzly Bears", 0)
	_summon("Brainwash", 1, bears)
	var lands: Array[CardInstance] = []
	for land_name in ["Forest", "Mountain", "Island", "Plains"]:
		lands.append(_summon(land_name, 0))
	g.awaiting_attackers = true
	screen._refresh()
	assert_eq(screen.mode, DuelScreen.Mode.ATTACKERS)
	screen._selected_attackers.clear()
	screen._selected_attackers.append(bears.id)
	return {"g": g, "bears": bears, "lands": lands}


static func _tapped(lands: Array[CardInstance]) -> int:
	var n := 0
	for land in lands:
		if land.tapped: n += 1
	return n


# ================================================================= R4 ==

func test_done_asks_pay_for_attacker_with_yes_and_no() -> void:
	var setup := _taxed_lineup()
	var g: MtgGame = setup.g
	screen._on_confirm()
	var held: PlayerChoice = g.awaiting_choice
	assert_not_null(held, "Done holds on the question")
	if held == null: return
	assert_eq(DuelScreen.choice_question(held),
		"Grizzly Bears can't attack unless its controller pays {3}. Pay for attacker? "
		+ "Paying taps Forest, Mountain and Island, unless you choose the mana.",
		"what a plain Yes taps since GitHub issue #70")
	assert_eq(DuelScreen.choice_options(held), ["Yes", "No", "Yes, choose the mana"],
		"the third since GitHub issue #32: the lands are not alike")
	assert_eq(_tapped(setup.lands), 0)
	screen._on_choice_option(0)
	assert_null(g.awaiting_choice)
	assert_true(g.combat.attackers.has(setup.bears.id))
	assert_eq(_tapped(setup.lands), 3, "paid automatically")


func test_no_on_the_overlay_keeps_it_home() -> void:
	var setup := _taxed_lineup()
	var g: MtgGame = setup.g
	screen._on_confirm()
	assert_not_null(g.awaiting_choice)
	if g.awaiting_choice == null: return
	screen._on_choice_option(1)
	assert_null(g.awaiting_choice)
	assert_false(g.awaiting_attackers)
	assert_false(g.combat.attackers.has(setup.bears.id))
	assert_eq(_tapped(setup.lands), 0)


func test_choose_mana_by_hand_names_the_mana_for_the_tax() -> void:
	Settings.set_value(Settings.CHOOSE_MANA, true)
	var setup := _taxed_lineup()
	var g: MtgGame = setup.g
	screen._on_confirm()
	assert_not_null(g.awaiting_choice)
	if g.awaiting_choice == null: return
	screen._on_choice_option(0)   # Yes
	var held: PlayerChoice = g.awaiting_choice
	assert_not_null(held, "the seat names the mana")
	if held == null: return
	assert_eq(DuelScreen.choice_question(held),
		"Pay for attacker: choose a card to tap for mana ({3} left to pay).")
	var labels := DuelScreen.choice_options(held)
	assert_eq(labels[-1], PlayerCommand.TAP_THE_REST)
	screen._on_choice_option(labels.size() - 1)   # Tap the rest for me
	assert_null(g.awaiting_choice)
	assert_true(g.combat.attackers.has(setup.bears.id))
	assert_eq(_tapped(setup.lands), 3)


# ================================================================= R1 ==

func test_the_computer_s_attack_holds_on_the_damage_order() -> void:
	var g := _window(1, Mtg.Step.DECLARE_ATTACKERS)
	g.rules.set_preset("modern_mana_burn")
	_summon("Furnace of Rath", 1)
	var bears := _summon("Grizzly Bears", 1)
	g.players[0].damage_prevention = 3
	g.awaiting_attackers = true
	screen._advancing = true
	assert_eq(g.declare_attackers(1, [bears.id]), "")
	var guard := 0
	while g.awaiting_choice == null and guard < 30 and g.current_step() != Mtg.Step.COMBAT_END:
		guard += 1
		if g.awaiting_blockers:
			assert_eq(g.declare_blockers(0, {}), "")
		else:
			assert_eq(g.pass_priority(g.priority_player), "")
	screen._advancing = false
	var held: PlayerChoice = g.awaiting_choice
	assert_not_null(held, "the damage step holds on the player's question")
	if held == null: return
	assert_eq(held.pid, 0)
	assert_eq(DuelScreen.choice_question(held), "Which applies first to the 2 damage from Grizzly Bears?")
	var lines := DuelScreen.choice_options(held)
	assert_eq(lines, ["Shield: prevent up to 3", "Furnace of Rath: the damage is doubled"])
	assert_eq(g.players[0].life, 20)
	screen._on_choice_option(1)
	assert_null(g.awaiting_choice)
	assert_eq(g.players[0].life, 19, "doubled to 4, three prevented")
	assert_eq(g.unanswered_choices.size(), 0, "nothing decided for the player")
