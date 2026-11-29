extends GameTest
## SHAHRAZAD'S SUB-BATTLE, HOSTED (round 6, fixer "subgame"; CR 726). A
## front end that can show a second duel says so ([method Subgame.host]);
## the engine then HOLDS the spell before it resolves
## ([member MtgGame.resolution_gate], [method Subgame.hold]): the
## sub-battle is begun and left to the host, every action of the main game
## is refused, and only when the child game has ended does an answer let
## the spell resolve and the loser's life be halved. With no host and a
## person at the table nobody plays the sub-battle for them; a network
## table cannot cast the card at all ([LanUnsupported]).

const DECK := ["Forest", "Forest", "Forest", "Forest", "Forest", "Forest",
	"Forest", "Forest", "Grizzly Bears", "Grizzly Bears", "Grizzly Bears",
	"Grizzly Bears", "Grizzly Bears", "Grizzly Bears", "Grizzly Bears",
	"Grizzly Bears", "Forest", "Forest", "Forest", "Forest"]


func before_each() -> void:
	CardPacks.set_enabled_many(CardPacks.available_ids(), true)
	super()
	Subgame.started = 0


func after_each() -> void:
	Subgame.drop(g)
	g = null


func after_all() -> void:
	CardPacks.set_enabled_many(CardPacks.available_ids(), false)


func _duel(deck0: Array, deck1: Array, seed_value := 77) -> void:
	g = MtgGame.new()
	g.setup(deck0, deck1, "Ann", "Bob", 20, 20, seed_value)
	g.start(0)


func _cast_and_pass() -> void:
	var spell := give_hand(0, "Shahrazad")
	advance_to_step(Mtg.Step.MAIN1)
	add_mana(0, Mtg.ManaColor.W, 2)
	assert_ok(g.cast_spell(0, spell))
	assert_ok(g.pass_priority(0))
	assert_ok(g.pass_priority(1))


func _library_ids(pid: int) -> Array:
	var ids: Array = []
	for inst in g.players[pid].library:
		ids.append(inst.id)
	ids.sort()
	return ids


func test_a_hosted_game_is_held_until_the_sub_battle_has_ended() -> void:
	_duel(DECK, DECK)
	Subgame.host(g)
	var before := [_library_ids(0), _library_ids(1)]
	_cast_and_pass()
	var sub := Subgame.holding(g)
	assert_not_null(sub, "the main game is held on the sub-battle")
	assert_eq(Subgame.started, 1)
	assert_eq(g.stack.size(), 1, "the spell waits on the stack")
	assert_eq(g.players[0].library.size() + g.players[1].library.size(), 0,
		"the libraries are in the sub-battle")
	assert_eq(g.awaiting_choice.prompt, Subgame.HOLD_PROMPT)
	assert_refused(g.pass_priority(0))
	assert_refused(g.pass_priority(1))
	var child := sub.child
	assert_true(child.mulligan_open, "left to the host: the mulligans are its to ask")
	assert_true(Subgame.hosted(child) == false, "the child is hosted only when its own table says so")
	assert_eq([child.players[0].life, child.players[1].life], [20, 20])
	assert_eq(child.players[0].hand.size(), 7)
	assert_eq(child.players[0].player_name, "Ann")
	# An answer while the sub-battle is still being played changes nothing.
	assert_ok(g.answer_choice(0))
	assert_eq(Subgame.holding(g), sub, "still held: the child has not ended")
	assert_eq(Subgame.started, 1, "and no second sub-battle was begun")
	assert_eq(g.players[1].life, 20)
	sub.start_play()
	assert_eq(child.turn_number, 1)
	assert_eq(child.active_player, sub.first)
	child.concede(1)
	assert_eq(g.players[1].life, 20, "the result waits for the host's answer")
	assert_ok(g.answer_choice(0))
	assert_null(Subgame.held(g))
	assert_null(g.awaiting_choice)
	assert_eq(g.players[0].life, 20)
	assert_eq(g.players[1].life, 10, "Bob did not win: half, rounded up")
	assert_eq([_library_ids(0), _library_ids(1)], before, "the same cards are back")
	assert_true(g.stack.is_empty())
	assert_false(g.game_over)
	assert_eq(g.priority_player, 0, "the main game goes on where it was")
	assert_eq(g.current_step(), Mtg.Step.MAIN1)
	assert_true(g.log_lines.has(Subgame.loss_line("Bob")), "the log says who lost")


func test_a_drawn_hosted_sub_battle_costs_both() -> void:
	_duel(DECK, DECK)
	Subgame.host(g)
	g.players[0].life = 7
	_cast_and_pass()
	var sub := Subgame.holding(g)
	sub.child.draw_game("test")
	assert_ok(g.answer_choice(0))
	assert_eq([g.players[0].life, g.players[1].life], [3, 10])


func test_a_library_under_seven_is_lost_in_the_deal_and_the_host_only_answers() -> void:
	_duel(DECK, ["Forest", "Forest"])
	Subgame.host(g)
	_cast_and_pass()
	# The child ended in its own deal: held once all the same, so the host
	# can say who lost; its answer resolves the spell.
	var sub := Subgame.holding(g)
	assert_not_null(sub)
	assert_true(sub.child.game_over)
	assert_eq(sub.child.winner, 0)
	assert_eq([g.players[0].life, g.players[1].life], [20, 20])
	assert_ok(g.answer_choice(0))
	assert_null(Subgame.held(g))
	assert_eq(Subgame.started, 1)
	assert_eq([g.players[0].life, g.players[1].life], [20, 10])
	assert_eq(g.players[1].library.size(), 2)


func test_the_gate_holds_nothing_else() -> void:
	_duel(DECK, DECK)
	Subgame.host(g)
	var bolt := give_hand(0, "Lightning Bolt")
	advance_to_step(Mtg.Step.MAIN1)
	add_mana(0, Mtg.ManaColor.R, 1)
	assert_ok(g.cast_spell(0, bolt, [TargetRef.player(1)]))
	resolve_stack()
	assert_eq(g.players[1].life, 17)
	assert_null(g.awaiting_choice)
	assert_eq(Subgame.started, 0)


func test_a_search_and_a_probe_begin_nothing_on_a_hosted_game() -> void:
	_duel(DECK, DECK)
	Subgame.host(g)
	var spell := give_hand(0, "Shahrazad")
	advance_to_step(Mtg.Step.MAIN1)
	add_mana(0, Mtg.ManaColor.W, 2)
	var mark := g.make_mark()
	assert_ok(g.cast_spell(0, spell))
	g.pass_priority(0)
	g.pass_priority(1)
	g.unmake_to(mark)
	g.end_search()
	assert_eq(Subgame.started, 0, "a search is no real resolution")
	assert_null(Subgame.held(g))
	assert_eq(g.players[0].library.size(), DECK.size())


func test_nobody_plays_a_persons_sub_battle_for_them() -> void:
	# No host, and a seat that wants to be asked: no sub-battle is played
	# out by stand-ins; the coin decides, and the log says so.
	_duel(DECK, DECK)
	g.interactive_choices = true
	g.set_agent(1, HumanAgent.new())
	_cast_and_pass()
	assert_eq(Subgame.started, 0)
	var lives := [g.players[0].life, g.players[1].life]
	lives.sort()
	assert_eq(lives, [10, 20])
	assert_eq(g.players[0].library.size(), DECK.size())


func test_a_hosted_sub_battle_never_starts_another() -> void:
	# No nesting (the owner, 2026-11-29): refused as a cast, and the gate
	# holds nothing in a sub-battle's game even where a host offered.
	_duel(DECK, DECK)
	Subgame.host(g)
	_cast_and_pass()
	var sub := Subgame.holding(g)
	var child := sub.child
	sub.start_play()
	Subgame.host(child)
	assert_null(Subgame.hold(child, g.stack[-1]), "no hold in a sub-battle's game")
	assert_null(Subgame.held(child))
	assert_eq(Subgame.started, 1)
	var data := CardRegistry.get_card("Shahrazad")
	assert_eq(String(data.cast_condition.call(child, 0)), Subgame.NESTED)
	assert_eq(String(data.cast_condition.call(g, 0)), "", "the main game is no sub-battle")
	LanUnsupported.mark(child)
	assert_eq(String(data.cast_condition.call(child, 0)), Subgame.NESTED, "the sub-battle's word first")
	child.concede(1)
	assert_ok(g.answer_choice(0))
	assert_eq(g.players[1].life, 10)


func test_a_sub_battle_dropped_with_its_screen_lets_go_of_the_game() -> void:
	_duel(DECK, DECK)
	Subgame.host(g)
	_cast_and_pass()
	var sub := Subgame.holding(g)
	Subgame.drop(g)
	assert_null(Subgame.held(g))
	assert_null(sub.parent)


# ------------------------------------------------------------------- LAN --

func _referee() -> SgPracticeMatch:
	var duel := SgPracticeMatch.new(42)
	duel.game = g
	g.set_agent(0, HumanAgent.new())
	g.set_agent(1, HumanAgent.new())
	g.interactive_choices = true
	duel.view(0)
	return duel


func _hand_row(view: Dictionary, card_name: String) -> Dictionary:
	for row in view.hand:
		if row.name == card_name:
			return row
	return {}


func test_a_network_table_refuses_the_cast_and_the_card_stays_in_hand() -> void:
	var spell := give_hand(0, "Shahrazad")
	var bolt := give_hand(0, "Lightning Bolt")
	advance_to_step(Mtg.Step.MAIN1)
	var duel := _referee()
	add_mana(0, Mtg.ManaColor.W, 2)
	add_mana(0, Mtg.ManaColor.R, 1)
	var view := duel.view(0)
	var row := _hand_row(view, "Shahrazad")
	assert_false(row.is_empty())
	assert_false(bool(row.playable), "never marked playable at a network table")
	assert_true(bool(_hand_row(view, "Lightning Bolt").playable), "every other card as before")
	var said := LanUnsupported.sentence("Shahrazad")
	assert_eq(said, "Shahrazad is not supported in LAN play.")
	for op in ["play", "prepare", "autoprepare"]:
		var action := {"op": op, "card": row.id, "kind": "spell", "index": -1, "x": 0, "mode": 0, "excluded": [], "count": 0}
		assert_eq(duel.act(0, action), said, "the %s op is refused with the reason" % op)
	assert_eq(g.cast_spell(0, spell), said, "and the engine itself refuses it there")
	assert_eq(spell.zone, Mtg.Zone.HAND)
	assert_true(g.stack.is_empty())
	assert_eq(g.players[0].mana_pool.total(), 3, "nothing was paid")
	assert_eq(Subgame.started, 0)
	assert_true(SgViewProtocol.game(duel.view(0)), "protocol 32's view as it was")
	assert_true(SgViewProtocol.game(duel.view(1)))
	assert_not_null(bolt)


func test_the_computer_never_tries_it_at_a_network_table() -> void:
	g.players[0].life = 5        # far behind: the wager it takes at a local table
	give_hand(0, "Shahrazad")
	advance_to_step(Mtg.Step.MAIN1)
	var local := AiPlayer.new(0, AiProfile.wizard())
	add_mana(0, Mtg.ManaColor.W, 2)
	assert_eq(local._cast_gate(g, g.players[0].hand[0]), "", "castable at a local table")
	LanUnsupported.mark(g)
	var pilot := AiPlayer.new(0, AiProfile.wizard())
	assert_eq(pilot._cast_gate(g, g.players[0].hand[0]), LanUnsupported.sentence("Shahrazad"))
	assert_ne(pilot.act(g), "cast Shahrazad")
	assert_eq(g.players[0].hand.size(), 1, "it stays in hand")


func test_every_listed_card_refuses_itself_and_only_at_a_network_table() -> void:
	# ONE LIST: the page's lines and the cast refusal read the same names.
	assert_eq(LanUnsupported.names(), ["Shahrazad"])
	assert_eq(LanUnsupported.lines(), ["Shahrazad — it starts a separate sub-battle, which a network table cannot host. It cannot be cast in LAN play."])
	for card_name in LanUnsupported.names():
		var data := CardRegistry.get_card(card_name)
		assert_not_null(data, card_name)
		assert_true(data.cast_condition.is_valid(), "%s carries the rider" % card_name)
		assert_eq(String(data.cast_condition.call(g, 0)), "", "%s: nothing at a local table" % card_name)
		var table := MtgGame.new()
		LanUnsupported.mark(table)
		assert_eq(String(data.cast_condition.call(table, 0)), LanUnsupported.sentence(card_name))


func test_the_card_reads_as_printed() -> void:
	var text := CardRegistry.get_card("Shahrazad").oracle_text
	assert_eq(text, "Players play a Magic subgame, using their libraries as their decks. Each player who doesn't win the subgame loses half their life, rounded up.")
