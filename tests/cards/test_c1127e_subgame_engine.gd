extends GameTest
## SHAHRAZAD'S SUBGAME, engine only (round 5, fixer "subgame"; CR 726).
## "Players play a Magic subgame, using their libraries as their decks.
## Each player who doesn't win the subgame loses half their life, rounded
## up." The machinery is engine/subgame.gd. These are the UNHOSTED duels —
## two computer seats, the sub-battle played out inside the resolution; a
## hosted one (the duel screen's) is tests/cards/test_c1127f_subgame_hosted.gd.

const DECK := ["Forest", "Forest", "Forest", "Forest", "Forest", "Forest",
	"Forest", "Forest", "Grizzly Bears", "Grizzly Bears", "Grizzly Bears",
	"Grizzly Bears", "Grizzly Bears", "Grizzly Bears", "Grizzly Bears",
	"Grizzly Bears", "Forest", "Forest", "Forest", "Forest"]


func before_each() -> void:
	CardPacks.set_enabled_many(CardPacks.available_ids(), true)
	super()
	Subgame.started = 0


func after_each() -> void:
	g = null


func after_all() -> void:
	CardPacks.set_enabled_many(CardPacks.available_ids(), false)


## A fresh duel on [param seed_value] with the two libraries given.
func _duel(deck0: Array, deck1: Array, seed_value := 77) -> void:
	g = MtgGame.new()
	g.setup(deck0, deck1, "P0", "P1", 20, 20, seed_value)
	g.start(0)


func _cast_shahrazad() -> void:
	var spell := give_hand(0, "Shahrazad")
	advance_to_step(Mtg.Step.MAIN1)
	add_mana(0, Mtg.ManaColor.W, 2)
	assert_ok(g.cast_spell(0, spell))
	resolve_stack()


func _library_ids(pid: int) -> Array:
	var ids: Array = []
	for inst in g.players[pid].library:
		ids.append(inst.id)
	ids.sort()
	return ids


func _fingerprint() -> String:
	var order: Array = []
	for pid in 2:
		for inst in g.players[pid].library:
			order.append(inst.id)
	return "%d/%d %s %d" % [g.players[0].life, g.players[1].life, str(order), g.rng.state]


func test_begin_moves_only_the_libraries_and_finish_brings_them_back() -> void:
	_duel(DECK, DECK)
	var hand_card := give_hand(0, "Shahrazad")
	var bear := put_battlefield(1, "Grizzly Bears")
	var before := [_library_ids(0), _library_ids(1)]
	var sub := Subgame.begin(g, 0)
	assert_not_null(sub)
	assert_eq(g.players[0].library.size(), 0, "the main library is in the subgame")
	assert_eq(g.players[1].library.size(), 0)
	assert_eq(hand_card.zone, Mtg.Zone.HAND, "a hand stays in the main game")
	assert_eq(bear.zone, Mtg.Zone.BATTLEFIELD)
	var child := sub.child
	assert_ne(child, g)
	for pid in 2:
		assert_eq(child.players[pid].life, 20, "a new game: 20 life")
		assert_eq(child.players[pid].hand.size() + child.players[pid].library.size(),
			DECK.size(), "the library is the deck")
		assert_eq(child.players[pid].hand.size(), 7 - child.mulligans_taken[pid])
		assert_eq(child.all_battlefield().size(), 0, "nothing of the main table is in it")
	assert_eq(child.turn_number, 1)
	assert_false(child.ante_enabled)
	child.concede(1)
	var losers := sub.finish()
	assert_eq(losers, [1])
	assert_false(g.game_over, "conceding the subgame is not conceding the duel")
	assert_eq([_library_ids(0), _library_ids(1)], before, "the same cards are back")
	assert_eq(g.players[0].life, 20, "finish only reports: the effect takes the life")


func test_the_subgame_is_played_and_the_loser_loses_half_rounded_up() -> void:
	# Seat 1's library is four cards: it cannot draw seven and loses the
	# subgame at its first state-based check (CR 726.1c).
	_duel(DECK, ["Forest", "Forest", "Forest", "Forest"])
	g.players[0].life = 13
	g.players[1].life = 13
	var before := [_library_ids(0), _library_ids(1)]
	_cast_shahrazad()
	assert_eq(Subgame.started, 1)
	assert_eq(g.players[0].life, 13, "the winner keeps their life")
	assert_eq(g.players[1].life, 6, "13 -> loses 7 (half, rounded up)")
	assert_eq([_library_ids(0), _library_ids(1)], before)
	assert_false(g.game_over)
	assert_true(g.stack.is_empty(), "Shahrazad finished resolving")
	assert_eq(g.current_step(), Mtg.Step.MAIN1, "the main game goes on where it was")
	assert_eq(g.priority_player, 0)


func test_a_drawn_subgame_costs_both_players_half() -> void:
	# Neither library holds seven cards: both lose the subgame at once.
	_duel(["Forest", "Forest", "Forest"], ["Forest", "Forest"])
	g.players[1].life = 7
	_cast_shahrazad()
	assert_eq(Subgame.started, 1)
	assert_eq(g.players[0].life, 10)
	assert_eq(g.players[1].life, 3, "7 -> loses 4")
	assert_eq(g.players[0].library.size(), 3)
	assert_eq(g.players[1].library.size(), 2)
	assert_false(g.game_over)


func test_an_empty_library_loses_the_subgame_not_the_duel() -> void:
	_duel(DECK, DECK)
	g.players[1].library.clear()
	_cast_shahrazad()
	assert_eq(g.players[0].life, 20)
	assert_eq(g.players[1].life, 10)
	assert_false(g.game_over)


func test_a_whole_subgame_between_two_computer_seats() -> void:
	_duel(DECK, DECK, 5)
	var before := [_library_ids(0), _library_ids(1)]
	_cast_shahrazad()
	assert_eq(Subgame.started, 1)
	var lives := [g.players[0].life, g.players[1].life]
	lives.sort()
	assert_eq(lives, [10, 20], "one seat won the subgame, the other lost half")
	assert_eq([_library_ids(0), _library_ids(1)], before)
	assert_true(Subgame.last_turns > 3, "a real duel was played (%d turns)" % Subgame.last_turns)
	assert_false(g.game_over)


func test_the_same_seed_plays_the_same_subgame() -> void:
	_duel(DECK, DECK, 5)
	_cast_shahrazad()
	var first := _fingerprint()
	var turns := Subgame.last_turns
	_duel(DECK, DECK, 5)
	_cast_shahrazad()
	assert_eq(_fingerprint(), first)
	assert_eq(Subgame.last_turns, turns)


func test_a_shahrazad_inside_the_subgame_is_refused_and_a_copy_does_nothing() -> void:
	# No nesting (the owner, 2026-11-29).
	_duel(DECK, DECK, 9)
	var sub := Subgame.begin(g, 0)
	var child := sub.child
	assert_true(Subgame.is_child(child))
	assert_false(Subgame.is_child(g))
	var seat := child.active_player
	var data := CardRegistry.get_card("Shahrazad")
	var spell := CardInstance.new(data, child._next_instance_id, seat)
	child._next_instance_id += 1
	child._instances[spell.id] = spell
	spell.zone = Mtg.Zone.HAND
	child.players[seat].hand.append(spell)
	for _i in 40:
		if child.current_step() == Mtg.Step.MAIN1 and child.stack.is_empty() \
				and child.priority_player == seat:
			break
		child.pass_priority(child.priority_player)
	child.players[seat].mana_pool.add(Mtg.ManaColor.W, 2)
	var cards_before := child.players[0].library.size() + child.players[1].library.size()
	assert_eq(child.cast_spell(seat, spell), Subgame.NESTED)
	assert_eq(Subgame.NESTED, "Shahrazad magical sub-battle will not be nested. Finish this sub-duel first!")
	assert_eq(spell.zone, Mtg.Zone.HAND, "the card stays in hand")
	assert_eq(child.cast_timing_refusal(seat, spell), Subgame.NESTED, "never playable there")
	var pilot := AiPlayer.new(seat, AiProfile.wizard())
	assert_eq(pilot._cast_gate(child, spell), Subgame.NESTED, "the computer reads the same refusal")
	# A copy that resolves there all the same (Fork, Twincast) does nothing.
	SubgameEffect.new().resolve(child, spell, seat, null)
	assert_eq(Subgame.started, 1, "no sub-battle of the sub-battle")
	assert_eq(child.players[0].library.size() + child.players[1].library.size(), cards_before)
	assert_eq(child.players[0].life + child.players[1].life, 40)
	assert_true(child.log_lines.has(Subgame.NESTED), "and says why")
	child.concede(0)
	assert_eq(sub.finish(), [0])


func test_the_preflight_probe_starts_no_subgame() -> void:
	# A hosted table with a seat that is asked: the probe begins nothing,
	# the gate begins the one sub-battle (lost here in its own deal).
	_duel(DECK, ["Forest", "Forest", "Forest", "Forest"])
	g.interactive_choices = true
	g.set_agent(1, _Asker.new())
	Subgame.host(g)
	var spell := give_hand(0, "Shahrazad")
	advance_to_step(Mtg.Step.MAIN1)
	add_mana(0, Mtg.ManaColor.W, 2)
	assert_ok(g.cast_spell(0, spell))
	assert_ok(g.pass_priority(0))
	assert_ok(g.pass_priority(1))
	assert_eq(Subgame.started, 1, "once: for the real resolution")
	assert_not_null(Subgame.holding(g), "held once, for the host to say who lost")
	assert_ok(g.answer_choice(0))
	assert_eq(Subgame.started, 1, "and the answer begins no second one")
	assert_eq(g.players[1].life, 10)


func test_a_search_starts_no_subgame() -> void:
	_duel(DECK, DECK)
	var spell := give_hand(0, "Shahrazad")
	advance_to_step(Mtg.Step.MAIN1)
	add_mana(0, Mtg.ManaColor.W, 2)
	var mark := g.make_mark()
	assert_ok(g.cast_spell(0, spell))
	resolve_stack()
	g.unmake_to(mark)
	g.end_search()
	assert_eq(Subgame.started, 0)
	assert_eq(g.players[0].life + g.players[1].life, 40)
	assert_eq(g.players[0].library.size(), DECK.size())


func test_the_card_reads_as_printed() -> void:
	var text := CardRegistry.get_card("Shahrazad").oracle_text
	assert_false(text.contains("Digital adaptation"))
	assert_string_contains(text, "Players play a Magic subgame")


class _Asker extends DecisionAgent:
	func wants_to_be_asked() -> bool:
		return true


func test_two_computer_seats_play_the_duel_through_a_subgame() -> void:
	# The subgame starts INSIDE a pilot's own action (its pass resolves the
	# spell), is played by two fresh pilots, and the main duel's pilots
	# then play on to its end.
	_duel(DECK, DECK, 21)
	g.players[0].life = 10
	var ai0 := AiPlayer.new(0, AiProfile.wizard())
	var ai1 := AiPlayer.new(1, AiProfile.wizard())
	g.set_agent(0, ai0)
	g.set_agent(1, ai1)
	give_hand(0, "Shahrazad")
	advance_to_step(Mtg.Step.MAIN1)
	add_mana(0, Mtg.ManaColor.W, 2)
	assert_eq(ai0.act(g), "cast Shahrazad")
	for _i in 6:
		if g.stack.is_empty():
			break
		if ai1.act(g) == "":
			ai0.act(g)
	assert_true(g.stack.is_empty())
	assert_eq(Subgame.started, 1)
	assert_true(Subgame.last_turns > 3, "played by the stand-in pilots")
	assert_eq(g.players[0].library.size() + g.players[1].library.size(), 2 * DECK.size())
	assert_true([[5, 20], [10, 10]].has([g.players[0].life, g.players[1].life]),
		"one seat lost half: %d / %d" % [g.players[0].life, g.players[1].life])
	assert_true(AiPlayer.play_out(g, ai0, ai1), "the main duel plays on to its end")
