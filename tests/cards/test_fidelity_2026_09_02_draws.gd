extends GameTest
## Fidelity lifts of 2026-09-02, the DRAW / DISCARD batch: Jandor's Ring
## discards THE LAST CARD YOU DREW THIS TURN as a cost (Oracle; mage-go's
## discardLastDrawnCost), Land Tax shuffles ONCE after its searches, Library
## of Leng lets an effect's discard go to the top of the library instead
## (Duel.hlp rulings: cost discards do not qualify, Psychic Purge still
## bites), and Ring of Ma'rûf — since 2026-12-09 the 1997 Ring: offered at
## its controller's draws on their own turn, it fetches any card of the
## 1997 game instead (`@RING_OF_MARUF`, Program/promptsX1.txt:353).


class Seat extends DecisionAgent:
	var cards: Array = []
	var yes := true
	var offered: Array = []     # [prompt, [ids]] per CARD question
	var yes_no_prompts: Array = []
	var numbers: Array = []
	var option_prompts: Array = []   # [prompt, options, hint] per OPTION question

	func answer_card(_game: MtgGame, _pid: int, candidates: Array[CardInstance],
			prompt: String) -> CardInstance:
		var ids: Array = []
		for inst in candidates:
			ids.append(inst.id)
		offered.append([prompt, ids])
		if cards.is_empty():
			return null if candidates.is_empty() else candidates[0]
		var want := int(cards.pop_front())
		if want == -1:
			return null
		for inst in candidates:
			if inst.id == want:
				return inst
		return null if candidates.is_empty() else candidates[0]

	func answer_yes_no(_game: MtgGame, _pid: int, prompt: String,
			_hint: bool) -> bool:
		yes_no_prompts.append(prompt)
		return yes

	## A number question is an OPTION question whose labels are the numbers.
	func answer_option(_game: MtgGame, _pid: int, _prompt: String,
			options: Array[String], hint: int) -> int:
		option_prompts.append([_prompt, options.duplicate(), hint])
		if numbers.is_empty():
			return hint
		var at := options.find(str(numbers.pop_front()))
		return at if at >= 0 else hint


func _seat(pid: int) -> Seat:
	var seat := Seat.new()
	g.set_agent(pid, seat)
	return seat


func _log_count(text: String) -> int:
	var n := 0
	for line in g.log_lines:
		if String(line).contains(text):
			n += 1
	return n


## Put [param name] on top of [param pid]'s library and draw it.
func _draw_named(pid: int, name: String) -> CardInstance:
	var inst := give_hand(pid, name)
	g.put_from_hand_on_top_of_library(inst)
	g.draw_cards(pid, 1)
	assert_eq(inst.zone, Mtg.Zone.HAND, "%s was drawn" % name)
	return inst


# ------------------------------------------------------------ Jandor's Ring --

func test_jandors_ring_cannot_be_activated_without_a_draw_this_turn() -> void:
	var ring := put_battlefield(0, "Jandor's Ring")
	give_hand(0, "Grizzly Bears")
	advance_to_step(Mtg.Step.MAIN1)
	add_mana(0, Mtg.ManaColor.C, 2)
	assert_refused(g.activate_ability(0, ring, 0, []), "drawn a card this turn")
	assert_eq(g.players[0].hand.size(), 1, "nothing was thrown away")


func test_jandors_ring_discards_the_last_card_drawn_this_turn() -> void:
	var ring := put_battlefield(0, "Jandor's Ring")
	advance_to_step(Mtg.Step.MAIN1)
	var kept := give_hand(0, "Grizzly Bears")
	var first := _draw_named(0, "Hill Giant")
	var last := _draw_named(0, "Gray Ogre")
	add_mana(0, Mtg.ManaColor.C, 2)
	assert_ok(g.activate_ability(0, ring, 0, []))
	assert_eq(last.zone, Mtg.Zone.GRAVEYARD, "the LAST card drawn is the cost")
	assert_eq(first.zone, Mtg.Zone.HAND, "an earlier draw stays")
	assert_eq(kept.zone, Mtg.Zone.HAND, "a card never drawn is not on offer")
	resolve_stack()
	assert_eq(g.players[0].hand.size(), 3, "two kept plus the fresh draw")
	assert_true(ring.tapped)


func test_jandors_ring_needs_the_last_drawn_card_still_in_hand() -> void:
	var ring := put_battlefield(0, "Jandor's Ring")
	advance_to_step(Mtg.Step.MAIN1)
	_draw_named(0, "Hill Giant")
	var mountain := _draw_named(0, "Mountain")
	assert_ok(g.play_land(0, mountain))
	add_mana(0, Mtg.ManaColor.C, 2)
	assert_refused(g.activate_ability(0, ring, 0, []), "no longer in your hand")


func test_jandors_ring_draw_history_resets_each_turn() -> void:
	var ring := put_battlefield(0, "Jandor's Ring")
	advance_to_step(Mtg.Step.MAIN1)
	_draw_named(0, "Hill Giant")
	advance_to_next_turn()   # P1's turn: P0 has drawn nothing THIS turn
	assert_ok(g.pass_priority(1))
	add_mana(0, Mtg.ManaColor.C, 2)
	assert_refused(g.activate_ability(0, ring, 0, []), "drawn a card this turn")


# ----------------------------------------------------------------- Land Tax --

func test_land_tax_shuffles_once_after_all_its_searches() -> void:
	watch_signals(g)
	put_battlefield(0, "Land Tax")
	put_battlefield(1, "Swamp")
	put_battlefield(1, "Swamp")
	var seat := _seat(0)
	advance_to_next_turn()
	advance_to_next_turn()   # P0's upkeep fired on the way to its MAIN1
	assert_eq(g.players[0].hand.size(), 4, "three basic lands fetched, plus the draw")
	assert_eq(seat.offered.size(), 3, "three searches")
	assert_eq(seat.offered[1][0], "Pick up to 2 more basic lands.")
	assert_eq(seat.offered[2][0], "Pick up to 1 more basic land.")
	assert_eq(_log_count("shuffles their library"), 1, "ONE shuffle, at the end")
	assert_signal_emit_count(g, "information_revealed", 3)
	assert_signal_emitted_with_parameters(g, "information_revealed", [-1, "Land Tax — found card", ["Forest"]])
	var last_find := -1
	var shuffle_at := -1
	for i in g.log_lines.size():
		var line := String(g.log_lines[i])
		if line.contains("searches their library and finds"):
			last_find = i
		if line.contains("shuffles their library"):
			shuffle_at = i
	assert_true(shuffle_at > last_find, "the shuffle follows the last find")


func test_land_tax_declined_neither_searches_nor_shuffles() -> void:
	put_battlefield(0, "Land Tax")
	put_battlefield(1, "Swamp")
	put_battlefield(1, "Swamp")
	var seat := _seat(0)
	seat.numbers = [0]
	advance_to_next_turn()
	advance_to_next_turn()
	assert_eq(g.players[0].hand.size(), 1, "just the draw")
	assert_eq(seat.offered.size(), 0, "no search")
	assert_eq(_log_count("shuffles their library"), 0, "no shuffle either")


# ---------------------------------------------------------- Library of Leng --

func _twist_one_card(caster: int, victim: int) -> void:
	var twist := give_hand(caster, "Mind Twist")
	add_mana(caster, Mtg.ManaColor.B, 1)
	add_mana(caster, Mtg.ManaColor.C, 1)
	assert_ok(g.cast_spell(caster, twist, [TargetRef.player(victim)], 1))
	resolve_stack()


func test_library_of_leng_offers_the_top_of_the_library_for_an_effects_discard() -> void:
	put_battlefield(0, "Library of Leng")
	var bears := give_hand(0, "Grizzly Bears")
	var seat := _seat(0)
	advance_to_next_turn()   # P1's main phase
	var library_before := g.players[0].library.size()
	_twist_one_card(1, 0)
	assert_eq(seat.yes_no_prompts, [
		"Library of Leng: Put Grizzly Bears on top of your library instead of into your graveyard?"])
	assert_eq(bears.zone, Mtg.Zone.LIBRARY, "discarded to the library")
	assert_eq(g.players[0].library.size(), library_before + 1)
	assert_true(g.players[0].library[-1] == bears, "on TOP of the library")
	assert_eq(g.players[0].graveyard.size(), 0)
	assert_eq(g.players[0].hand.size(), 0, "it was still discarded")


func test_library_of_leng_declined_sends_the_card_to_the_graveyard() -> void:
	put_battlefield(0, "Library of Leng")
	var bears := give_hand(0, "Grizzly Bears")
	var seat := _seat(0)
	seat.yes = false
	advance_to_next_turn()
	_twist_one_card(1, 0)
	assert_eq(seat.yes_no_prompts.size(), 1, "asked once")
	assert_eq(bears.zone, Mtg.Zone.GRAVEYARD)


func test_library_of_leng_ignores_a_cost_discard() -> void:
	# Duel.hlp, Library of Leng: "Effects that require you to discard as
	# part of the cost of playing them do not force you to discard" —
	# Jandor's Ring's cost goes to the graveyard, no question asked.
	put_battlefield(0, "Library of Leng")
	var ring := put_battlefield(0, "Jandor's Ring")
	var seat := _seat(0)
	advance_to_step(Mtg.Step.MAIN1)
	var drawn := _draw_named(0, "Grizzly Bears")
	add_mana(0, Mtg.ManaColor.C, 2)
	assert_ok(g.activate_ability(0, ring, 0, []))
	assert_eq(drawn.zone, Mtg.Zone.GRAVEYARD)
	assert_eq(seat.yes_no_prompts.size(), 0, "a cost discard is not an effect's")


func test_library_of_leng_keeps_psychic_purge_biting() -> void:
	# Duel.hlp: "you are still discarding, just to your library rather than
	# your graveyard. So if you're forced to discard Psychic Purge, your
	# opponent loses 5 life, even if you discard the Purge to your library."
	put_battlefield(0, "Library of Leng")
	var purge := give_hand(0, "Psychic Purge")
	_seat(0)
	advance_to_next_turn()
	_twist_one_card(1, 0)
	assert_eq(purge.zone, Mtg.Zone.LIBRARY)
	assert_eq(g.players[1].life, 15, "the Purge still punished its discarder")


func test_psychic_purge_bites_an_opponent_s_wheel_of_fortune() -> void:
	# A whole hand discarded (MtgGame.discard_hand) is still each card's
	# discard: the Purge's own ability fires, as it does for a chosen or a
	# random discard (Pack 10's B8 found it silent, 2026-11-06).
	var purge := give_hand(0, "Psychic Purge")
	advance_to_next_turn()
	advance_to_step(Mtg.Step.MAIN1)
	var wheel := give_hand(1, "Wheel of Fortune")
	add_mana(1, Mtg.ManaColor.R, 1)
	add_mana(1, Mtg.ManaColor.C, 2)
	assert_ok(g.cast_spell(1, wheel, []))
	resolve_stack()
	assert_eq(purge.zone, Mtg.Zone.GRAVEYARD)
	assert_eq(g.players[1].life, 15, "the Wheel's caster lost 5")
	assert_eq(g.players[0].life, 20)


func test_library_of_leng_applies_to_your_own_wheel_of_fortune() -> void:
	# Duel.hlp: "using Sindbad or Wheel of Fortune is considered a forced
	# discard" — the classic Leng + Wheel: the hand goes on top of the
	# library and the seven draws bring it right back.
	put_battlefield(0, "Library of Leng")
	var bears := give_hand(0, "Grizzly Bears")
	var giant := give_hand(0, "Hill Giant")
	var wheel := give_hand(0, "Wheel of Fortune")
	var seat := _seat(0)
	advance_to_step(Mtg.Step.MAIN1)
	add_mana(0, Mtg.ManaColor.R, 1)
	add_mana(0, Mtg.ManaColor.C, 2)
	assert_ok(g.cast_spell(0, wheel, []))
	resolve_stack()
	assert_eq(seat.yes_no_prompts.size(), 2, "asked per card")
	assert_eq(g.players[0].hand.size(), 7)
	assert_true(g.players[0].hand.has(bears), "Bears came straight back")
	assert_true(g.players[0].hand.has(giant), "so did the Giant")
	assert_eq(g.players[0].graveyard.size(), 1, "only the Wheel itself")
	assert_eq(g.players[1].hand.size(), 7, "the opponent just wheels")


func test_library_of_leng_only_helps_its_own_controller() -> void:
	put_battlefield(0, "Library of Leng")
	var bears := give_hand(1, "Grizzly Bears")
	var seat := _seat(1)
	advance_to_step(Mtg.Step.MAIN1)
	_twist_one_card(0, 1)
	assert_eq(seat.yes_no_prompts.size(), 0, "P1 has no Library")
	assert_eq(bears.zone, Mtg.Zone.GRAVEYARD)


# ---------------------------------------------------------- Ring of Ma'rûf --
# THE 1997 RING (2026-12-09, a player's report: "Ring of Ma'ruf doesn't do
# anything"). At a draw of its controller's on their own turn, with the
# Ring untapped and {5} payable, the seat is asked; yes pays {5}, taps the
# Ring, puts the card picked from the 1997 game's list into the hand and
# exiles the Ring, and the draw does not happen.

const RING := preload("res://cards/sets/arn/ring_of_ma_ruf.gd")


func _ring_ready(pid := 0) -> CardInstance:
	var ring := put_battlefield(pid, "Ring of Ma'rûf")
	advance_to_step(Mtg.Step.MAIN1)
	add_mana(pid, Mtg.ManaColor.C, 5)
	return ring


func test_ring_of_maruf_replaces_a_draw_with_any_card() -> void:
	var ring := _ring_ready()
	var seat := _seat(0)
	seat.numbers = ["Black Lotus"]
	var library_before := g.players[0].library.size()
	g.draw_cards(0, 1)
	assert_eq(g.players[0].hand.size(), 1)
	assert_eq(g.players[0].hand[0].data.card_name, "Black Lotus", "the card picked")
	assert_eq(g.players[0].hand[0].owner_id, 0)
	assert_eq(g.players[0].library.size(), library_before, "no card was drawn")
	assert_eq(ring.zone, Mtg.Zone.EXILE, "the Ring is used up")
	assert_eq(g.players[0].mana_pool.total(), 0, "{5} was paid")
	assert_true(g.players[0].deck_names.has("Black Lotus"), "announced")
	g.draw_cards(0, 1)
	assert_eq(g.players[0].library.size(), library_before - 1, "the next draw is a draw")


func test_ring_of_maruf_asks_first_then_with_the_original_prompt() -> void:
	_ring_ready()
	var seat := _seat(0)
	g.draw_cards(0, 1)
	assert_eq(seat.yes_no_prompts, [RING.USE_PROMPT])
	assert_eq(seat.option_prompts.size(), 1)
	assert_eq(seat.option_prompts[0][0], "Ring of Ma'ruf: Select target out of play card.")
	assert_eq(seat.option_prompts[0][1], CardRegistry.original_names(),
		"the list is the 1997 game's cards")


func test_ring_of_maruf_declined_lets_the_draw_happen() -> void:
	var ring := _ring_ready()
	var seat := _seat(0)
	seat.yes = false
	var library_before := g.players[0].library.size()
	g.draw_cards(0, 1)
	assert_eq(g.players[0].library.size(), library_before - 1, "a plain draw")
	assert_eq(ring.zone, Mtg.Zone.BATTLEFIELD)
	assert_false(ring.tapped)
	assert_eq(g.players[0].mana_pool.total(), 5, "nothing was paid")
	assert_eq(seat.option_prompts.size(), 0)


func test_ring_of_maruf_needs_five_mana() -> void:
	var ring := put_battlefield(0, "Ring of Ma'rûf")
	advance_to_step(Mtg.Step.MAIN1)
	add_mana(0, Mtg.ManaColor.C, 4)
	var seat := _seat(0)
	g.draw_cards(0, 1)
	assert_eq(seat.yes_no_prompts.size(), 0, "not offered")
	assert_eq(ring.zone, Mtg.Zone.BATTLEFIELD)
	assert_eq(g.players[0].hand.size(), 1, "a plain draw")


func test_ring_of_maruf_needs_to_be_untapped() -> void:
	var ring := _ring_ready()
	ring.tapped = true
	var seat := _seat(0)
	g.draw_cards(0, 1)
	assert_eq(seat.yes_no_prompts.size(), 0, "not offered")
	assert_eq(ring.zone, Mtg.Zone.BATTLEFIELD)


func test_ring_of_maruf_only_on_its_controller_s_turn() -> void:
	var ring := put_battlefield(1, "Ring of Ma'rûf")
	advance_to_step(Mtg.Step.MAIN1)   # P0's turn
	add_mana(1, Mtg.ManaColor.C, 5)
	var seat := _seat(1)
	g.draw_cards(1, 1)
	assert_eq(seat.yes_no_prompts.size(), 0, "not on the opponent's turn")
	assert_eq(ring.zone, Mtg.Zone.BATTLEFIELD)
	assert_eq(g.players[1].hand.size(), 1, "a plain draw")


func test_ring_of_maruf_is_offered_in_the_draw_step() -> void:
	var ring := put_battlefield(0, "Ring of Ma'rûf")
	for i in 5:
		put_battlefield(0, "Mountain")
	advance_to_next_turn()   # P1's turn
	var seat := _seat(0)
	seat.numbers = ["Shivan Dragon"]
	advance_to_next_turn()   # P0's next turn: the draw step's draw
	assert_eq(seat.yes_no_prompts, [RING.USE_PROMPT])
	assert_eq(ring.zone, Mtg.Zone.EXILE)
	var names: Array = []
	for inst in g.players[0].hand:
		names.append(inst.data.card_name)
	assert_eq(names, ["Shivan Dragon"], "the draw step's draw was the wish")


func test_ring_of_maruf_has_no_button() -> void:
	var ring := put_battlefield(0, "Ring of Ma'rûf")
	assert_eq(ring.data.activated_abilities.size(), 0, "used only at a draw, as in 1997")


func test_ring_of_maruf_computer_takes_the_best_card_of_its_library() -> void:
	_ring_ready()
	g.set_agent(0, DecisionAgent.new())   # the hint: the 1997 computer's pick
	g.players[0].library.append(_make_instance(0, "Shivan Dragon"))
	g.players[0].library.append(_make_instance(0, "Grizzly Bears"))
	g.draw_cards(0, 1)
	assert_eq(g.players[0].hand[0].data.card_name, "Shivan Dragon")


func test_ring_of_maruf_computer_takes_city_of_brass_from_an_empty_list() -> void:
	_ring_ready()
	g.set_agent(0, DecisionAgent.new())
	assert_eq(RING.best_for(g, 0, [] as Array[String]), "City of Brass")


func test_ring_of_maruf_list_is_the_1997_game_only() -> void:
	var names := CardRegistry.original_names()
	assert_gt(names.size(), 500)
	assert_true(names.has("Black Lotus"))
	assert_true(names.has("City of Brass"))
	var sorted := names.duplicate()
	sorted.sort()
	assert_eq(names, sorted, "in name order")
	for card_name in names:
		var data := CardRegistry.get_card(card_name)
		assert_true(CardRegistry.SET_ORDER.has(data.set_code), "%s is a base card" % card_name)


func test_ring_of_maruf_the_computer_uses_it_in_its_draw_step() -> void:
	# The computer's pick is its own wish engine's (engine/ai/wish_reads.gd,
	# tests/ai/test_c1209_wish_reads.gd): five Mountains all spent on the
	# Ring, nothing castable now, so the strongest body castable on them
	# next turn.
	var ring := put_battlefield(0, "Ring of Ma'rûf")
	for i in 5:
		put_battlefield(0, "Mountain")
	advance_to_next_turn()   # P1's turn
	g.set_agent(0, AiPlayer.new(0, AiProfile.wizard()))
	advance_to_step(Mtg.Step.DRAW)
	assert_eq(g.active_player, 0)
	advance_to_step(Mtg.Step.MAIN1)
	assert_eq(ring.zone, Mtg.Zone.EXILE, "the computer used the Ring, as in 1997")
	assert_eq(g.players[0].hand.size(), 1)
	var wished: CardData = g.players[0].hand[0].data
	assert_true(wished.is_creature(), "%s" % wished.card_name)
	assert_lte(wished.cost.mana_value(), 5, "castable on the five Mountains")


func test_ring_of_maruf_new_card_is_undone_with_the_search() -> void:
	var before_names: Array[String] = g.players[0].deck_names.duplicate()
	var next_id := g._next_instance_id
	var mark := g.make_mark()
	var made := g.put_new_card_into_hand(0, "Black Lotus")
	assert_not_null(made)
	assert_eq(made.zone, Mtg.Zone.HAND)
	g.unmake_to(mark)
	g.end_search()
	assert_eq(g.players[0].hand.size(), 0, "the journal took the card back")
	assert_eq(g.players[0].deck_names, before_names)
	assert_eq(g._next_instance_id, next_id)
	assert_false(g._instances.has(made.id))


func test_ring_of_maruf_unknown_name_makes_nothing() -> void:
	assert_null(g.put_new_card_into_hand(0, "No Such Card"))
	assert_eq(g.players[0].hand.size(), 0)
