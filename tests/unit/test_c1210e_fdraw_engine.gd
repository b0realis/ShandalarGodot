extends GameTest
## THE 1997 POTENTIAL DRAW IN THE ENGINE (rules-engine campaign 2026-12-10,
## fdraw; docs/duel-todo.md §6.20d). Manual p.130: *"the single card that you
## would normally draw is represented in your hand by a face-down 'potential
## draw.' The card itself is still in your library."* `Duel.hlp`, topic
## **Draw a Card**: the draws are taken *"by clicking on the face down
## representations one at a time. Each time you draw a card in this way, it
## is considered a fast effect"*, and *"Both before and after you actually
## draw, there is an opportunity for both you and your opponent to use fast
## effects"*.
##
## Under `RulesOptions.potential_draws` a person's draw step OWES its draws
## (MtgGame.owe_draws): the normal one and Howling Mine's wait in the hand
## (MtgPlayer.potential_draws), MtgGame.draw_potential takes one at a time
## with priority — each a real draw, every replacement and trigger as
## before — and the step does not end while one waits (the next is drawn as
## every player passes). The modern answer, and every computer seat, draw as
## the step begins, exactly as before.


const SANCTUARY_ASKS: String = preload("res://cards/sets/2ed/island_sanctuary.gd").QUESTION


func before_each() -> void:
	super()
	advance_to_step(Mtg.Step.MAIN1)


func after_each() -> void:
	g = null


func _person(pid := 0) -> HumanAgent:
	var human := HumanAgent.new()
	g.set_agent(pid, human)
	g.interactive_choices = true
	return human


## The 1997 answer for a person at seat 0.
func _fifth_person() -> HumanAgent:
	g.rules.potential_draws = true
	return _person(0)


## Pass (declaring nothing) until turn [param turn]'s draw step holds
## priority, or a question holds the duel.
func _to_draw_step(turn: int) -> void:
	var guard := 0
	while not g.game_over and guard < 400 and g.awaiting_choice == null \
			and not (g.turn_number == turn and g.current_step() == Mtg.Step.DRAW):
		_advance_once()
		guard += 1


# ============================================================ the fork --

func test_the_modern_answer_draws_as_the_step_begins() -> void:
	_person(0)
	var hand := g.players[0].hand.size()
	_to_draw_step(3)
	assert_eq(g.current_step(), Mtg.Step.DRAW)
	assert_eq(g.players[0].hand.size(), hand + 1, "drawn before anybody could act")
	assert_eq(g.players[0].potential_draws, 0)


func test_a_persons_draw_waits_in_the_hand_and_is_taken() -> void:
	_fifth_person()
	var hand := g.players[0].hand.size()
	var library := g.players[0].library.size()
	_to_draw_step(3)
	assert_eq(g.current_step(), Mtg.Step.DRAW)
	assert_eq(g.priority_player, 0, "the drawing seat holds priority with it waiting")
	assert_eq(g.players[0].potential_draws, 1, "one potential draw")
	assert_eq(g.players[0].hand.size(), hand, "no card has moved")
	assert_eq(g.players[0].library.size(), library, "the card itself is still in the library")
	assert_eq(g.potential_draw_refusal(0), "")
	assert_ok(g.draw_potential(0))
	assert_eq(g.players[0].hand.size(), hand + 1, "drawn")
	assert_eq(g.players[0].library.size(), library - 1)
	assert_eq(g.players[0].drawn_this_turn.size(), 1, "a real draw")
	assert_eq(g.players[0].potential_draws, 0)
	assert_eq(g.priority_player, 0, "and the seat keeps priority (CR 117.3c)")
	assert_eq(g.current_step(), Mtg.Step.DRAW, "in the draw step")
	assert_refused(g.draw_potential(0), "no card to draw")


func test_a_computer_seat_draws_at_once() -> void:
	g.rules.potential_draws = true
	g.interactive_choices = true
	g.set_agent(0, AiPlayer.new(0, AiProfile.wizard()))
	var hand := g.players[0].hand.size()
	_to_draw_step(3)
	assert_eq(g.current_step(), Mtg.Step.DRAW)
	assert_eq(g.players[0].potential_draws, 0, "the computer never waits")
	assert_eq(g.players[0].hand.size(), hand + 1, "drawn as the step began")


func test_the_heuristic_seat_draws_at_once() -> void:
	g.rules.potential_draws = true
	var hand := g.players[0].hand.size()
	_to_draw_step(3)
	assert_eq(g.players[0].potential_draws, 0)
	assert_eq(g.players[0].hand.size(), hand + 1)


func test_the_first_players_first_draw_is_still_skipped() -> void:
	var filler: Array = []
	for i in 30:
		filler.append("Forest")
	g = MtgGame.new()
	g.setup(filler, filler, "P0", "P1", 20, 20, 424242)
	g.rules.potential_draws = true
	_person(0)
	g.start(0)
	_to_draw_step(1)
	assert_eq(g.turn_number, 1)
	assert_eq(g.players[0].potential_draws, 0, "play or draw: nothing owed")


# ============================================================ the timing --

func test_only_the_drawing_seat_with_priority_may_take_it() -> void:
	_fifth_person()
	_person(1)
	_to_draw_step(3)
	assert_refused(g.draw_potential(1), "no card to draw")
	assert_ok(g.pass_priority(0))
	assert_eq(g.priority_player, 1, "the opponent's window, the draw still waiting")
	assert_eq(g.players[0].potential_draws, 1)
	assert_refused(g.draw_potential(0), "priority")


func test_the_step_does_not_end_while_one_waits() -> void:
	_fifth_person()
	var hand := g.players[0].hand.size()
	_to_draw_step(3)
	assert_ok(g.pass_priority(0))
	assert_ok(g.pass_priority(1))
	assert_eq(g.current_step(), Mtg.Step.DRAW, "still the draw step")
	assert_eq(g.players[0].hand.size(), hand + 1, "the waiting draw was drawn")
	assert_eq(g.players[0].potential_draws, 0)
	assert_eq(g.priority_player, 0, "and the active player has priority again")
	assert_ok(g.pass_priority(0))
	assert_ok(g.pass_priority(1))
	assert_eq(g.current_step(), Mtg.Step.MAIN1, "none left: the step ends")
	assert_eq(g.players[0].hand.size(), hand + 1, "one draw, never two")


func test_a_draw_may_be_taken_with_the_stack_full() -> void:
	_fifth_person()
	var mine := put_battlefield(1, "Howling Mine")
	var hand := g.players[0].hand.size()
	_to_draw_step(3)
	assert_eq(g.stack.size(), 1, "the Mine's trigger waits on the stack")
	assert_eq(g.players[0].potential_draws, 1, "the normal draw waits in the hand")
	assert_ok(g.draw_potential(0))
	assert_eq(g.players[0].hand.size(), hand + 1, "drawn in response")
	assert_eq(g.stack.size(), 1)
	resolve_stack()
	assert_eq(g.players[0].potential_draws, 1, "the Mine's card is owed, not drawn")
	assert_eq(g.players[0].hand.size(), hand + 1)
	assert_ok(g.draw_potential(0))
	assert_eq(g.players[0].hand.size(), hand + 2)
	assert_eq(mine.zone, Mtg.Zone.BATTLEFIELD)


func test_a_tapped_mine_still_owes_nothing() -> void:
	_fifth_person()
	var mine := put_battlefield(1, "Howling Mine")
	_to_draw_step(3)
	assert_eq(g.stack.size(), 1)
	mine.tapped = true   # tapped in response (CR 603.4: asked again as it resolves)
	resolve_stack()
	assert_eq(g.players[0].potential_draws, 1, "the normal draw only")


func test_the_modern_mine_draws_its_card_at_once() -> void:
	_person(0)
	put_battlefield(1, "Howling Mine")
	var hand := g.players[0].hand.size()
	_to_draw_step(3)
	resolve_stack()
	assert_eq(g.players[0].hand.size(), hand + 2)
	assert_eq(g.players[0].potential_draws, 0)


func test_grafted_skullcap_owes_its_card_too() -> void:
	CardPacks.set_enabled("pack-10", true)
	_fifth_person()
	put_battlefield(0, "Grafted Skullcap")
	_to_draw_step(3)
	resolve_stack()
	assert_eq(g.players[0].potential_draws, 2, "the normal draw and the Skullcap's")
	CardPacks.set_enabled("pack-10", false)


func test_owing_outside_the_draw_step_draws_now() -> void:
	_fifth_person()
	var hand := g.players[0].hand.size()
	g.owe_draws(0, 1)   # turn 1, main phase: no draw step to wait in
	assert_eq(g.players[0].hand.size(), hand + 1)
	assert_eq(g.players[0].potential_draws, 0)


# ================================================== every draw as before --

func test_drawing_from_an_empty_library_still_loses() -> void:
	_fifth_person()
	_to_draw_step(3)
	assert_eq(g.players[0].potential_draws, 1)
	g.players[0].library.clear()
	assert_false(g.game_over, "owing a draw is not drawing one")
	assert_ok(g.draw_potential(0))
	assert_true(g.game_over, "the draw from an empty library loses (CR 704.5b)")
	assert_eq(g.winner, 1)


func test_an_untaken_draw_from_an_empty_library_loses_as_the_step_ends() -> void:
	_fifth_person()
	_to_draw_step(3)
	g.players[0].library.clear()
	assert_ok(g.pass_priority(0))
	assert_ok(g.pass_priority(1))
	assert_true(g.game_over)
	assert_eq(g.winner, 1)


func test_each_draw_is_heard_by_a_draw_trigger() -> void:
	_fifth_person()
	put_battlefield(1, "Underworld Dreams")
	put_battlefield(1, "Howling Mine")
	_to_draw_step(3)
	var life := g.players[0].life
	resolve_stack()   # the Mine: a second potential draw, nothing drawn yet
	assert_eq(g.players[0].life, life, "a potential draw is no draw")
	assert_ok(g.draw_potential(0))
	assert_eq(g.stack.size(), 1, "Underworld Dreams heard the draw")
	resolve_stack()
	assert_eq(g.players[0].life, life - 1)
	assert_ok(g.draw_potential(0))
	resolve_stack()
	assert_eq(g.players[0].life, life - 2, "once per draw")


func test_a_one_shot_replacement_made_while_it_waits_catches_it() -> void:
	_fifth_person()
	_to_draw_step(3)
	var hand := g.players[0].hand.size()
	var life := g.players[0].life
	# What happens instead is written on the game (the pre-flight probe runs
	# it once more over a snapshot and puts the game back).
	g.replace_next_draw(0, func(game: MtgGame, pid: int, ctx: Dictionary) -> void:
		game.players[pid].life += 10 if bool(ctx["in_draw_step"]) else 1, "Words of the test")
	assert_ok(g.draw_potential(0))
	assert_eq(g.players[0].life, life + 10, "replaced once, in the draw step")
	assert_eq(g.players[0].hand.size(), hand, "and nothing drawn")
	assert_eq(g.players[0].potential_draws, 0, "the potential draw is spent")


func test_chains_exempts_the_first_draw_of_the_step_only() -> void:
	g.rules.potential_draws = true
	var human := _person(0)
	g.interactive_choices = false   # the heuristic discards for the seat
	put_battlefield(1, "Chains of Mephistopheles")
	put_battlefield(1, "Howling Mine")
	_to_draw_step(3)
	resolve_stack()
	assert_eq(g.players[0].potential_draws, 2)
	var graveyard := g.players[0].graveyard.size()
	assert_ok(g.draw_potential(0))
	assert_eq(g.players[0].graveyard.size(), graveyard, "the first draw of the step is exempt")
	assert_ok(g.draw_potential(0))
	assert_eq(g.players[0].graveyard.size(), graveyard + 1, "the second is Chains': a card discarded")
	assert_not_null(human)


# ============================================ declining: Island Sanctuary --

func test_island_sanctuary_asks_as_a_potential_draw_is_taken() -> void:
	put_battlefield(0, "Island Sanctuary")
	var human := _fifth_person()
	var hand := g.players[0].hand.size()
	_to_draw_step(3)
	assert_null(g.awaiting_choice, "nothing is asked until a draw is taken")
	assert_eq(g.players[0].potential_draws, 1)
	assert_ok(g.draw_potential(0))
	assert_not_null(g.awaiting_choice, "held for the person")
	if g.awaiting_choice == null: return
	assert_eq(g.awaiting_choice.prompt, SANCTUARY_ASKS)
	assert_eq(g.awaiting_choice.source, MtgGame.DRAW_STEP_SOURCE)
	assert_eq(g.awaiting_choice.pid, 0)
	assert_eq(g.players[0].potential_draws, 1, "nothing happened while held")
	assert_refused(g.cancel_choice(), "must be answered")
	assert_ok(g.answer_choice(true))
	assert_null(g.awaiting_choice)
	assert_eq(g.players[0].potential_draws, 0, "declined: it disappears")
	assert_eq(g.players[0].hand.size(), hand, "and nothing was drawn")
	assert_eq(g.players[0].drawn_this_turn.size(), 0)
	assert_eq(g.priority_player, 0, "the seat keeps priority")
	assert_eq(g.current_step(), Mtg.Step.DRAW)
	assert_eq(g.unanswered_choices.size(), 0, "nothing decided for the person")
	assert_false(human.has_parked(), "the answer was spent")


func test_island_sanctuary_answered_no_draws_it() -> void:
	put_battlefield(0, "Island Sanctuary")
	_fifth_person()
	var hand := g.players[0].hand.size()
	_to_draw_step(3)
	assert_ok(g.draw_potential(0))
	assert_not_null(g.awaiting_choice)
	if g.awaiting_choice == null: return
	assert_ok(g.answer_choice(false))
	assert_eq(g.players[0].hand.size(), hand + 1, "drawn")
	assert_eq(g.players[0].potential_draws, 0)


func test_island_sanctuary_asks_as_the_step_draws_the_rest() -> void:
	put_battlefield(0, "Island Sanctuary")
	_fifth_person()
	var hand := g.players[0].hand.size()
	_to_draw_step(3)
	assert_ok(g.pass_priority(0))
	assert_ok(g.pass_priority(1))
	assert_not_null(g.awaiting_choice, "the step's own draw holds the same question")
	if g.awaiting_choice == null: return
	assert_eq(g.awaiting_choice.prompt, SANCTUARY_ASKS)
	assert_eq(g.current_step(), Mtg.Step.DRAW)
	assert_ok(g.answer_choice(false))
	assert_eq(g.players[0].hand.size(), hand + 1)
	assert_eq(g.priority_player, 0, "priority again in the draw step")
	assert_eq(g.current_step(), Mtg.Step.DRAW)
	assert_ok(g.pass_priority(0))
	assert_ok(g.pass_priority(1))
	assert_eq(g.current_step(), Mtg.Step.MAIN1)


func test_fasting_still_skips_the_whole_step() -> void:
	put_battlefield(0, "Fasting")
	_fifth_person()
	var hand := g.players[0].hand.size()
	_to_draw_step(3)
	assert_not_null(g.awaiting_choice, "Fasting asks as the step would begin")
	if g.awaiting_choice == null: return
	assert_ok(g.answer_choice(true))
	assert_eq(g.current_step(), Mtg.Step.MAIN1, "no draw step at all")
	assert_eq(g.players[0].potential_draws, 0, "and nothing owed")
	assert_eq(g.players[0].hand.size(), hand)


func test_fasting_declined_leaves_the_draw_waiting() -> void:
	put_battlefield(0, "Fasting")
	_fifth_person()
	_to_draw_step(3)
	assert_not_null(g.awaiting_choice)
	if g.awaiting_choice == null: return
	assert_ok(g.answer_choice(false))
	assert_eq(g.current_step(), Mtg.Step.DRAW)
	assert_eq(g.players[0].potential_draws, 1, "the step goes on with its draw waiting")


# ======================================================== the journal --

func test_taking_one_is_undone_by_the_search_journal() -> void:
	_fifth_person()
	_to_draw_step(3)
	var hand := g.players[0].hand.size()
	g.undo_log = UndoLog.new()
	var mark := g.make_mark()
	assert_ok(g.draw_potential(0))
	assert_eq(g.players[0].potential_draws, 0)
	g.unmake_to(mark)
	g.undo_log = null
	assert_eq(g.players[0].potential_draws, 1, "the count is journaled")
	assert_eq(g.players[0].hand.size(), hand)


func test_owing_one_is_undone_by_the_search_journal() -> void:
	_fifth_person()
	_to_draw_step(3)
	g.undo_log = UndoLog.new()
	var mark := g.make_mark()
	resolve_stack()
	g.owe_draws(0, 1)
	assert_eq(g.players[0].potential_draws, 2)
	g.unmake_to(mark)
	g.undo_log = null
	assert_eq(g.players[0].potential_draws, 1)


# ================================ the draw step's other questions, per draw --

func _stack_library(pid: int, top_first: Array) -> Array[CardInstance]:
	var out: Array[CardInstance] = []
	for i in range(top_first.size() - 1, -1, -1):
		var card := give_hand(pid, String(top_first[i]))
		g.put_from_hand_on_top_of_library(card)
		out.push_front(card)
	return out


func test_abundance_holds_each_question_of_a_taken_draw() -> void:
	CardPacks.set_enabled("pack-10", true)
	put_battlefield(0, "Abundance")
	_fifth_person()
	_to_draw_step(3)
	assert_null(g.awaiting_choice, "nothing asked before the draw is taken")
	var top := _stack_library(0, ["Grizzly Bears", "Hill Giant", "Forest"])
	assert_ok(g.draw_potential(0))
	assert_not_null(g.awaiting_choice, "held on Abundance's choice")
	if g.awaiting_choice == null:
		CardPacks.set_enabled("pack-10", false)
		return
	assert_string_contains(g.awaiting_choice.prompt, "Abundance")
	assert_ok(g.answer_choice(1))   # reveal until a land
	assert_not_null(g.awaiting_choice, "held again: the order of the two on the bottom")
	if g.awaiting_choice != null:
		assert_ok(g.answer_choice(top[0].id))
	assert_null(g.awaiting_choice)
	assert_eq(top[2].zone, Mtg.Zone.HAND, "the land revealed went to the hand")
	assert_eq(g.players[0].potential_draws, 0)
	assert_eq(g.priority_player, 0)
	CardPacks.set_enabled("pack-10", false)


func test_two_replacements_ask_their_order_as_a_draw_is_taken() -> void:
	CardPacks.set_enabled("pack-10", true)
	put_battlefield(0, "Island Sanctuary")
	put_battlefield(0, "Abundance")
	_fifth_person()
	var hand := g.players[0].hand.size()
	_to_draw_step(3)
	assert_ok(g.draw_potential(0))
	assert_not_null(g.awaiting_choice)
	if g.awaiting_choice == null:
		CardPacks.set_enabled("pack-10", false)
		return
	assert_eq(g.awaiting_choice.prompt, "Which replacement applies to your draw first?")
	var index: int = g.awaiting_choice.options.find("Island Sanctuary")
	assert_true(index >= 0)
	assert_ok(g.answer_choice(index))
	assert_not_null(g.awaiting_choice, "then the Sanctuary's own question")
	if g.awaiting_choice != null:
		assert_eq(g.awaiting_choice.prompt, SANCTUARY_ASKS)
		assert_ok(g.answer_choice(true))
	assert_null(g.awaiting_choice)
	assert_eq(g.players[0].hand.size(), hand, "declined (CR 616.1: the player's order)")
	assert_eq(g.players[0].potential_draws, 0)
	CardPacks.set_enabled("pack-10", false)


func test_breathstealers_crypt_asks_a_person_as_the_creature_is_drawn() -> void:
	CardPacks.set_enabled("pack-8", true)
	put_battlefield(1, "Breathstealer's Crypt")
	_fifth_person()
	_to_draw_step(3)
	var giant := give_hand(0, "Hill Giant")
	g.put_from_hand_on_top_of_library(giant)
	var life := g.players[0].life
	assert_ok(g.draw_potential(0))
	assert_not_null(g.awaiting_choice, "held: pay 3 life or discard it")
	if g.awaiting_choice != null:
		assert_string_contains(g.awaiting_choice.prompt, "Breathstealer's Crypt")
		assert_ok(g.answer_choice(true))
	assert_null(g.awaiting_choice)
	assert_eq(giant.zone, Mtg.Zone.HAND, "paid: kept")
	assert_eq(g.players[0].life, life - 3)
	assert_eq(g.players[0].potential_draws, 0)
	CardPacks.set_enabled("pack-8", false)
