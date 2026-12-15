extends GameTest
## A COIN FLIP IS ANNOUNCED, AND A BURN AND A FLIP CROSS THE WIRE (the
## duel-screen campaign of 2026-12-15).
##
## The engine: [method MtgGame.flip_coin] dispatches one
## [constant Mtg.EventType.COIN_FLIPPED] a flip — the seat, the answer and
## the name of the card resolving — before the caller acts on the flip,
## and never inside a search or a probe. No rule reads it: the flips and
## what they decide are the same with a listener and without one.
##
## The wire: the referee ([SgPracticeMatch]) tells both seats a mana burn
## (`burn`: seat, amount) and a card's flip (`coin`: seat, won, card) as
## events of the view, each with a serial of its own, and a seat refuses a
## view whose event is of an unknown kind, lacks a key, carries one too
## many, or holds a value outside its bounds ([method
## SgViewProtocol.table_event]).

var events: Array = []


func before_all() -> void:
	CardRegistry.ensure_loaded()


func before_each() -> void:
	super.before_each()
	events.clear()
	g.event_occurred.connect(func(event: GameEvent) -> void: events.append(event))
	advance_to_step(Mtg.Step.MAIN1)
	events.clear()


func _flips() -> Array:
	return events.filter(func(event: GameEvent) -> bool:
		return event.type == Mtg.EventType.COIN_FLIPPED)


# ============================================================ the engine --

func test_a_flip_is_announced_once_with_its_seat_and_answer() -> void:
	var won := g.flip_coin(1)
	var flips := _flips()
	assert_eq(flips.size(), 1, "one flip, one event")
	assert_eq(int(flips[0].data.player), 1)
	assert_eq(bool(flips[0].data.won), won, "the event carries the flip's own answer")
	assert_eq(str(flips[0].data.source), "", "outside a resolution no card is named")


func test_a_cards_flip_names_the_card_and_comes_before_what_it_decides() -> void:
	var bottle := put_battlefield(0, "Bottle of Suleiman")
	add_mana(0, Mtg.ManaColor.R, 1)
	assert_ok(g.activate_ability(0, bottle, 0, []))
	events.clear()
	resolve_stack()
	var flips := _flips()
	assert_eq(flips.size(), 1, "the Bottle flips once")
	assert_eq(str(flips[0].data.source), "Bottle of Suleiman")
	assert_eq(int(flips[0].data.player), 0)
	# What the flip decided — a token arriving or five damage — is told after it.
	var at := events.find(flips[0])
	var after := events.slice(at + 1).map(func(event: GameEvent) -> int: return event.type)
	var decided: int = Mtg.EventType.ENTERS_BATTLEFIELD if bool(flips[0].data.won) \
		else Mtg.EventType.DAMAGE_DEALT
	assert_true(after.has(decided), "the result follows the flip (%s)" % str(after))
	var before := events.slice(0, at).map(func(event: GameEvent) -> int: return event.type)
	assert_false(before.has(decided), "and nothing of it comes before")


func test_a_run_of_flips_is_an_event_each_in_order() -> void:
	var clash := give_hand(0, "Mana Clash")
	add_mana(0, Mtg.ManaColor.R, 1)
	assert_ok(g.cast_spell(0, clash, [TargetRef.player(1)]))
	events.clear()
	resolve_stack()
	var flips := _flips()
	assert_gt(flips.size(), 1, "Mana Clash flips for both players")
	assert_eq(flips.size() % 2, 0, "a flip each a round")
	for i in flips.size():
		assert_eq(int(flips[i].data.player), i % 2, "you, then the opponent, each round")
		assert_eq(str(flips[i].data.source), "Mana Clash")
	# The run ends on two flips won, and only there.
	for round in flips.size() / 2:
		var both: bool = bool(flips[round * 2].data.won) and bool(flips[round * 2 + 1].data.won)
		assert_eq(both, round == flips.size() / 2 - 1, "round %d" % round)


func test_nothing_is_announced_inside_a_search() -> void:
	var mark := g.make_mark()
	g.flip_coin(0)
	g.flip_coin(1)
	g.unmake_to(mark)
	g.end_search()
	assert_eq(_flips().size(), 0, "a search's flips are told to nobody")
	g.flip_coin(0)
	assert_eq(_flips().size(), 1, "control: outside it the flip is told")


func test_nothing_is_announced_inside_a_probe() -> void:
	g._probing = true
	g.flip_coin(0)
	g._probing = false
	assert_eq(_flips().size(), 0)


func test_no_rule_reads_the_event() -> void:
	# Two duels of one seed, one of them listened to: the same flips, the
	# same lives after the same Mana Clash.
	var results: Array = []
	for listened in [true, false]:
		var game := MtgGame.new()
		var filler: Array = []
		for i in 30:
			filler.append("Forest")
		game.setup(filler, filler, "P0", "P1", 20, 20, 777)
		game.start(0)
		var heard: Array = []
		if listened:
			game.event_occurred.connect(func(event: GameEvent) -> void: heard.append(event.type))
		var flips: Array = []
		for i in 12:
			flips.append(game.flip_coin(i % 2))
		results.append([flips, game.players[0].life, game.players[1].life, game.rng.state])
	assert_eq(results[0], results[1])


# ============================================================== the wire --

func _referee() -> SgPracticeMatch:
	var referee := SgPracticeMatch.new(42)
	referee.game = g
	g.interactive_choices = true
	g.set_agent(0, HumanAgent.new())
	g.set_agent(1, HumanAgent.new())
	referee.view(0)   # the referee listens from its first view on
	return referee


func _notices(view: Dictionary, kind: String) -> Array:
	return (view.presentation.events as Array).filter(func(event: Dictionary) -> bool:
		return event.kind == kind)


func test_a_burn_reaches_both_seats() -> void:
	var referee := _referee()
	g.rules.mana_burn = true
	add_mana(1, Mtg.ManaColor.G, 3)
	advance_to_step(Mtg.Step.COMBAT_BEGIN)
	assert_eq(g.players[1].life, 17, "control: three mana burned seat 1")
	for seat in 2:
		var view := referee.view(seat)
		assert_true(SgViewProtocol.game(view), "seat %d's view passes the protocol check" % seat)
		var burns := _notices(view, "burn")
		assert_eq(burns.size(), 1, "seat %d is told the burn" % seat)
		assert_eq(burns[0].keys().size(), 4)
		assert_eq(int(burns[0].seat), 1, "the referee's own seat number")
		assert_eq(int(burns[0].amount), 3)
		assert_gt(int(burns[0].serial), 0)


func test_a_flip_reaches_both_seats_with_a_serial_of_its_own() -> void:
	var referee := _referee()
	var bottle := put_battlefield(0, "Bottle of Suleiman")
	add_mana(0, Mtg.ManaColor.R, 1)
	assert_ok(g.activate_ability(0, bottle, 0, []))
	resolve_stack()
	var won: bool = _flips()[0].data.won
	for seat in 2:
		var view := referee.view(seat)
		assert_true(SgViewProtocol.game(view), "seat %d's view passes the protocol check" % seat)
		var coins := _notices(view, "coin")
		assert_eq(coins.size(), 1)
		assert_eq(int(coins[0].seat), 0)
		assert_eq(bool(coins[0].won), won)
		assert_eq(str(coins[0].card), "Bottle of Suleiman")
	# Its serial is no sound's: a seat orders its sounds against its flips by them.
	var view0 := referee.view(0)
	var coin_serial := int(_notices(view0, "coin")[0].serial)
	for cue: Dictionary in view0.presentation.cues:
		assert_ne(int(cue.serial), coin_serial, "the flip's serial is its own")
	var later := (view0.presentation.cues as Array).filter(func(cue: Dictionary) -> bool:
		return int(cue.serial) > coin_serial)
	assert_gt(later.size(), 0, "what the flip decided sounds after it")


func test_a_run_of_flips_keeps_its_order_on_the_wire() -> void:
	var referee := _referee()
	var clash := give_hand(0, "Mana Clash")
	add_mana(0, Mtg.ManaColor.R, 1)
	assert_ok(g.cast_spell(0, clash, [TargetRef.player(1)]))
	resolve_stack()
	var coins := _notices(referee.view(1), "coin")
	var told := _flips()
	assert_eq(coins.size(), told.size())
	var last := 0
	for i in coins.size():
		assert_gt(int(coins[i].serial), last, "serials rise")
		last = int(coins[i].serial)
		assert_eq(int(coins[i].seat), int(told[i].data.player))
		assert_eq(bool(coins[i].won), bool(told[i].data.won))


func test_the_referee_tells_nothing_of_a_probe_and_keeps_64() -> void:
	var referee := _referee()
	g._probing = true
	g.flip_coin(0)
	g._probing = false
	assert_eq(_notices(referee.view(0), "coin").size(), 0)
	for i in 80:
		g.flip_coin(i % 2)
	var view := referee.view(0)
	assert_eq((view.presentation.events as Array).size(), 64, "the newest 64, as every event")
	assert_true(SgViewProtocol.game(view))


func test_a_view_survives_the_wire_and_back() -> void:
	var referee := _referee()
	g.flip_coin(1)
	g.rules.mana_burn = true
	add_mana(0, Mtg.ManaColor.G, 2)
	advance_to_step(Mtg.Step.COMBAT_BEGIN)
	var sent := SgProtocol.encode({"type": "view", "game": referee.view(1)})
	var back: Variant = JSON.parse_string(sent)
	assert_true(back is Dictionary and SgViewProtocol.game(back.game), "JSON's numbers are floats; the check takes them")
	assert_eq(int(_notices(back.game, "coin")[0].seat), 1)
	assert_eq(int(_notices(back.game, "burn")[0].amount), 2)


# ------------------------------------------------- a seat refuses garbage --

const GOOD_BURN := {"serial": 5, "kind": "burn", "seat": 1, "amount": 3}
const GOOD_COIN := {"serial": 6, "kind": "coin", "seat": 0, "won": true, "card": "Mana Clash"}


func _with(base: Dictionary, key: String, value: Variant) -> Dictionary:
	var out := base.duplicate()
	out[key] = value
	return out


func _without(base: Dictionary, key: String) -> Dictionary:
	var out := base.duplicate()
	out.erase(key)
	return out


func test_the_four_kinds_are_accepted() -> void:
	assert_true(SgViewProtocol.table_event(GOOD_BURN))
	assert_true(SgViewProtocol.table_event(GOOD_COIN))
	assert_true(SgViewProtocol.table_event(_with(GOOD_COIN, "card", "")), "a flip with no card")
	assert_true(SgViewProtocol.table_event(_with(GOOD_BURN, "amount", 3.0)), "JSON's whole float")
	assert_true(SgViewProtocol.table_event({"serial": 1, "kind": "dies", "card": "o12", "sacrificed": false}))
	assert_true(SgViewProtocol.table_event({"serial": 1, "kind": "draw", "card": "o12", "sacrificed": false}))


func test_a_garbled_event_is_refused() -> void:
	var bad: Array = [
		null, 7, "burn", [],
		{},
		_with(GOOD_BURN, "kind", "explode"),
		_with(GOOD_BURN, "kind", 4),
		_without(GOOD_BURN, "amount"),
		_with(GOOD_BURN, "extra", 1),
		_with(GOOD_BURN, "seat", 2),
		_with(GOOD_BURN, "seat", -1),
		_with(GOOD_BURN, "seat", "1"),
		_with(GOOD_BURN, "amount", 0),
		_with(GOOD_BURN, "amount", -3),
		_with(GOOD_BURN, "amount", 1.5),
		_with(GOOD_BURN, "amount", SgDuelPresentation.MAX_BURN + 1),
		_with(GOOD_BURN, "amount", INF),
		_with(GOOD_BURN, "amount", "3"),
		_with(GOOD_BURN, "serial", 0),
		_with(GOOD_BURN, "serial", "5"),
		# a burn wearing a flip's keys, and the other way round
		{"serial": 5, "kind": "burn", "seat": 1, "won": true, "card": "x"},
		{"serial": 5, "kind": "coin", "seat": 1, "amount": 3},
		_without(GOOD_COIN, "won"),
		_with(GOOD_COIN, "won", 1),
		_with(GOOD_COIN, "won", "true"),
		_with(GOOD_COIN, "card", 5),
		_with(GOOD_COIN, "card", null),
		_with(GOOD_COIN, "card", "x".repeat(SgDuelPresentation.MAX_COIN_CARD + 1)),
		_with(GOOD_COIN, "card", "Mana\u0007Clash"),
		_with(GOOD_COIN, "card", "Mana" + String.chr(0x202e) + "Clash"),
		_with(GOOD_COIN, "seat", 2),
		_with(GOOD_COIN, "sacrificed", false),
		{"serial": 1, "kind": "dies", "card": "o12"},
		{"serial": 1, "kind": "dies", "card": "o12", "sacrificed": false, "seat": 0},
	]
	for event: Variant in bad:
		assert_false(SgViewProtocol.table_event(event), "refused: %s" % str(event).left(90))


func test_a_view_with_one_bad_event_is_refused_whole() -> void:
	var referee := _referee()
	g.flip_coin(0)
	var view := referee.view(0)
	assert_true(SgViewProtocol.game(view), "control")
	var spoiled := view.duplicate(true)
	spoiled.presentation.events[0].seat = 9
	assert_false(SgViewProtocol.game(spoiled))
	spoiled = view.duplicate(true)
	spoiled.presentation.events.append({"serial": 99, "kind": "coin", "seat": 0, "won": true})
	assert_false(SgViewProtocol.game(spoiled))


func test_the_referee_bounds_what_it_sends() -> void:
	var huge := GameEvent.new(Mtg.EventType.MANA_BURN, {"player": 0, "amount": 5000000})
	assert_eq(int(SgDuelPresentation.table_notice(huge).amount), SgDuelPresentation.MAX_BURN)
	var named := GameEvent.new(Mtg.EventType.COIN_FLIPPED,
		{"player": 1, "won": false, "source": "N".repeat(400)})
	var notice := SgDuelPresentation.table_notice(named)
	assert_eq(str(notice.card).length(), SgDuelPresentation.MAX_COIN_CARD)
	notice["serial"] = 1
	assert_true(SgViewProtocol.table_event(notice))
	var odd := GameEvent.new(Mtg.EventType.COIN_FLIPPED, {"player": 1, "won": true, "source": "A\u0007B"})
	assert_eq(str(SgDuelPresentation.table_notice(odd).card), "", "a name that is not display text is left out")
	assert_eq(SgDuelPresentation.table_notice(GameEvent.new(Mtg.EventType.MANA_BURN,
		{"player": 0, "amount": 0})), {}, "no burn, no event")
	assert_eq(SgDuelPresentation.table_notice(GameEvent.new(Mtg.EventType.MANA_BURN,
		{"player": 4, "amount": 2})), {})
	assert_eq(SgDuelPresentation.table_notice(GameEvent.new(Mtg.EventType.LIFE_LOST,
		{"player": 0, "amount": 2})), {}, "only the two kinds")
