extends GutTest
## AN OWNER CHANGED DURING AN ADVENTURE DUEL IS CHANGED FOR GOOD (the
## owner's player report of 2026-11-29: "Bronze Tablet did not work. I used
## two copies with opponent hp at 1 on two Moxen. The info page (both
## graveyards etc) showed the exchange had happened. After the match I still
## had the 2x Tablets in my deck and no Moxen."): [method DuelSpoils.settle]
## reads [member DuelReport.owner_changes] of every FINISHED duel — a win, a
## loss, a concession, a draw — card by card, its first owner to its last:
##  - a card the hero ends up owning that the creature owned joins the
##    collection in no deck, as a card won (the 500-card bag too);
##  - a card the hero owned that the creature ends up owning leaves the
##    collection and the deck in use, as a stake lost (the copy in the deck
##    in use) — unless the duel only LENT it (a basic land padding the deck,
##    a next-duel gift in play, a creature's deck under "Try this deck");
##  - a STAKE is never counted twice ([member DuelReport.stakes]): the
##    creature's taken by a Darkpact is gained once, the hero's taken by one
##    is lost once, whatever the result;
##  - the duel's ante pile moves nothing (Contract from Below, Demonic
##    Attorney, Rebirth, Jeweled Bird, Timmerian Fiends' and Amulet of Quoz's
##    ante): the stakes stay the meeting's.
## The report's own case is played for real: the hero's two Bronze Tablets
## on the creature's two Moxen, the creature at 1 life unable to pay.

var base: Dictionary
var player: AdventurePlayer


func before_all() -> void:
	var setup := AdventureSetup.new()
	setup.player_name = "Tablet Player"
	setup.color = "green"
	setup.difficulty = 0
	setup.walker = "male"
	setup.seed_text = "1129"
	var record := setup.resolve({})
	var hero := AdventurePlayer.begin(record, AdventureSetup.make_world(record))
	base = JSON.parse_string(JSON.stringify(hero.to_dict()))


func before_each() -> void:
	player = AdventurePlayer.from_dict(JSON.parse_string(JSON.stringify(base)))
	player.monsters = []
	player.monster_timer = 4   # never a special meeting: no reward card
	_deck(_green_deck())


func _deck(names: Array) -> void:
	player.cards = []
	for card_name in names:
		player.cards.append({"card": String(card_name), "decks": [0]})
	player.current_deck = 0


func _green_deck() -> Array:
	var out: Array = []
	for i in 12:
		out.append("Forest")
	for i in 4:
		out.append("Llanowar Elves")
	for i in 4:
		out.append("Grizzly Bears")
	for i in 2:
		out.append("Giant Growth")
	for i in 2:
		out.append("Bronze Tablet")
	return out


## No castle or dungeon left to hint at (the cards come at once).
func _no_hints() -> void:
	for slot in player.world.encounters:
		(slot as Dictionary)["clues"] = 7


## A Witch (row 1) met on black (1); the hero's stake made [param stake]
## (its first copy in the bag) so a test knows it.
func _meeting(stake := "Llanowar Elves") -> Dictionary:
	var meeting := CreatureMeeting.meet(player, 1, 1)
	meeting["hero_ante"] = [stake] as Array[String]
	meeting["hero_ante_at"] = [_place(stake)] as Array[int]
	return meeting


func _place(card_name: String) -> int:
	for i in player.cards.size():
		if String(player.cards[i]["card"]) == card_name:
			return i
	return -1


func _count(card_name: String) -> int:
	var n := 0
	for entry in player.cards:
		if String((entry as Dictionary)["card"]) == card_name:
			n += 1
	return n


func _change(id: int, card_name: String, from: int, to: int) -> Dictionary:
	return {"id": id, "card": card_name, "from": from, "to": to}


## A finished duel's report: [param result] from the hero's side, the
## owner changes [param changes]; the stakes' ids [param stakes] (the
## hero's 800, the creature's 900 by default); dealt the deck in use as
## it stands, unless [param dealt] says otherwise.
func _report(result: int, changes: Array = [], stakes: Array = [[800], [900]], dealt: Array = []) -> DuelReport:
	var report := DuelReport.new()
	report.finished = true
	report.result = result
	report.winner = {1: 0, 0: 1}.get(result, -1)
	report.lives_start = [5, 6] as Array[int]
	report.lives_end = [5, 0] as Array[int]
	report.hero_life = 5
	for change in changes:
		report.owner_changes.append(change as Dictionary)
	report.stakes = stakes
	report.dealt = dealt if not dealt.is_empty() else [Array(player.deck_cards()), []]
	return report


func _exchange(spoils: Dictionary) -> Dictionary:
	return spoils.get("exchange", {}) as Dictionary


# ------------------------------------------------- the player's report --

## The meeting's own duel dealt headless ([HeadlessDuel], the hero first,
## the creature at 1 life — it cannot pay the Tablet's 10 life); the hero's
## two Tablets brought into play and turned on two Moxen of the creature's;
## the creature then concedes ([param hero_wins]) or the hero does.
func _tablet_duel(meeting: Dictionary, hero_wins: bool) -> DuelReport:
	var config := CreatureMeeting.duel_config(player, meeting)
	config.lives = [20, 1]
	config.first_player = 0
	config.rng_seed = 1129
	var duel: HeadlessDuel = await HeadlessDuel.begin(config)
	var game := duel.game
	var stakes := DuelReport.stakes_of(game)
	assert_eq((stakes[0] as Array).size(), 1, "the hero's stake in the ante")
	var guard := 0
	while game.current_step() != Mtg.Step.MAIN1 and guard < 50:
		game.pass_priority(game.priority_player)
		guard += 1
	assert_eq(game.active_player, 0)
	assert_eq(game.current_step(), Mtg.Step.MAIN1)
	var tablets: Array[CardInstance] = []
	var hero := game.players[0]
	for pile: Array in [hero.hand, hero.library]:
		for inst: CardInstance in pile.duplicate():
			if inst.data.card_name == "Bronze Tablet":
				pile.erase(inst)
				tablets.append(inst)
	assert_eq(tablets.size(), 2, "both Tablets of the deck in use were dealt")
	for tablet in tablets:
		game._put_on_battlefield(tablet, 0)
		tablet.tapped = false
		tablet.summoning_sick = false
	var moxen: Array[CardInstance] = []
	for mox_name in ["Mox Pearl", "Mox Sapphire"]:
		var mox := CardInstance.new(CardRegistry.get_card(mox_name), game._next_instance_id, 1)
		game._next_instance_id += 1
		game._instances[mox.id] = mox
		game._put_on_battlefield(mox, 1)
		moxen.append(mox)
	for i in 2:
		game.players[0].mana_pool.add(Mtg.ManaColor.C, 4)
		assert_eq(game.activate_ability(0, tablets[i], 0, [TargetRef.card(moxen[i])]), "")
		guard = 0
		while not game.stack.is_empty() and guard < 20:
			game.pass_priority(game.priority_player)
			guard += 1
		assert_eq(moxen[i].owner_id, 0, "the creature at 1 life could not pay: the Mox is the hero's")
		assert_eq(tablets[i].owner_id, 1, "and the Tablet the creature's")
	game.concede(1 if hero_wins else 0)
	var report := duel.report()
	report.stakes = stakes
	assert_true(report.finished, report.describe())
	assert_eq(report.owner_changes.size(), 4)
	return report


func test_the_players_report_two_tablets_on_two_moxen_won() -> void:
	_no_hints()
	var meeting := _meeting()
	var report := await _tablet_duel(meeting, true)
	var spoils := DuelSpoils.settle(player, meeting, report)
	assert_eq(int(spoils["result"]), DuelSpoils.WON)
	assert_eq(_count("Bronze Tablet"), 0, "the Tablets are the creature's now")
	assert_false("Bronze Tablet" in player.deck_cards(), "and out of the deck in use")
	assert_eq(_count("Mox Pearl"), 1)
	assert_eq(_count("Mox Sapphire"), 1)
	assert_eq(player.cards[_place("Mox Pearl")], {"card": "Mox Pearl", "decks": []}, "in no deck, as a card won")
	assert_eq(_count("Llanowar Elves"), 4, "a win loses no stake")
	var lines: Array = _exchange(spoils).get("lines", [])
	assert_true("You now own Mox Pearl." in lines, "%s" % [lines])
	assert_true("You now own Mox Sapphire." in lines, "%s" % [lines])
	assert_eq(lines.count("Bronze Tablet is lost to the Witch."), 2, "%s" % [lines])


func test_the_players_report_two_tablets_on_two_moxen_lost() -> void:
	var meeting := _meeting()
	var report := await _tablet_duel(meeting, false)
	var spoils := DuelSpoils.settle(player, meeting, report)
	assert_eq(int(spoils["result"]), DuelSpoils.LOST)
	assert_eq(spoils["lost"], ["Llanowar Elves"] as Array[String], "the stake lost, as ever")
	assert_eq(_count("Llanowar Elves"), 3)
	assert_eq(_count("Bronze Tablet"), 0)
	assert_eq(_count("Mox Pearl") + _count("Mox Sapphire"), 2, "the exchange stands whoever won")


# ------------------------------------------------------- every result --

func test_every_finished_result_keeps_the_exchange() -> void:
	var cases := [[DuelSpoils.WON, false], [DuelSpoils.LOST, false], [DuelSpoils.DRAWN, false],
		[DuelSpoils.LOST, true]]
	for case in cases:
		before_each()
		_no_hints()
		var meeting := _meeting()
		meeting["conceded"] = bool(case[1])
		var report := _report(int(case[0]), [_change(5, "Bronze Tablet", 0, 1), _change(77, "Mox Jet", 1, 0)])
		var spoils := DuelSpoils.settle(player, meeting, report)
		var what := "result %d conceded %s" % [int(case[0]), case[1]]
		assert_eq(_count("Bronze Tablet"), 1, what)
		assert_eq(_count("Mox Jet"), 1, what)
		assert_eq(_exchange(spoils).get("gained", []), ["Mox Jet"], what)
		assert_eq(_exchange(spoils).get("lost", []), ["Bronze Tablet"], what)


func test_an_unfinished_duel_changes_nothing() -> void:
	var meeting := _meeting()
	var report := _report(DuelSpoils.WON, [_change(5, "Bronze Tablet", 0, 1), _change(77, "Mox Jet", 1, 0)])
	report.finished = false
	var cards := player.cards.duplicate(true)
	var spoils := DuelSpoils.settle(player, meeting, report)
	assert_eq(int(spoils["result"]), DuelSpoils.DRAWN)
	assert_eq(player.cards, cards)
	assert_true(_exchange(spoils).get("lines", []).is_empty())


func test_a_card_that_went_and_came_back_changed_nothing() -> void:
	var meeting := _meeting()
	var cards := player.cards.duplicate(true)
	var report := _report(DuelSpoils.DRAWN, [_change(5, "Bronze Tablet", 0, 1), _change(77, "Mox Jet", 1, 0),
		_change(77, "Mox Jet", 0, 1), _change(5, "Bronze Tablet", 1, 0)])
	var spoils := DuelSpoils.settle(player, meeting, report)
	assert_eq(player.cards, cards)
	assert_true(_exchange(spoils).get("lines", []).is_empty())


# ------------------------------------------------------- the stakes --

## The hero's Darkpact on the creature's stake ("You own target card in the
## ante"): the stake is the hero's once — won or not, the cards or the clue.
func test_darkpact_on_the_creatures_stake_is_gained_once() -> void:
	_no_hints()
	var meeting := _meeting()
	var stake := String((meeting["creature_ante"] as Array)[0])
	var owned := player.cards.size()
	var spoils := DuelSpoils.settle(player, meeting, _report(DuelSpoils.WON, [_change(900, stake, 1, 0)]))
	var won: Array = spoils["cards"]
	assert_eq(String(won[0]), stake, "the stake still first among the cards won")
	assert_eq(player.cards.size(), owned + won.size(), "the stake once, not twice")
	assert_eq(spoils["kept"], Array(won) as Array[String], "every card won is the hero's")
	assert_eq(_exchange(spoils).get("gained", []), [stake])
	# The clue taken: the cards forfeited, the stake the hero's all the same.
	before_each()
	for slot in player.world.encounters:
		(slot as Dictionary)["clues"] = 0
	meeting = _meeting()
	stake = String((meeting["creature_ante"] as Array)[0])
	var had := _count(stake)
	spoils = DuelSpoils.settle(player, meeting, _report(DuelSpoils.WON, [_change(900, stake, 1, 0)]))
	assert_true(bool(spoils["asks"]), "a clue to offer")
	DuelSpoils.choose(player, meeting, spoils, false)
	assert_eq(spoils["took"], "clue")
	assert_eq(_count(stake), had + 1, "the clue taken: the stake still the hero's")
	for result in [DuelSpoils.LOST, DuelSpoils.DRAWN]:
		before_each()
		meeting = _meeting()
		stake = String((meeting["creature_ante"] as Array)[0])
		had = _count(stake)
		owned = player.cards.size()
		spoils = DuelSpoils.settle(player, meeting, _report(result, [_change(900, stake, 1, 0)]))
		assert_eq(_count(stake), had + 1, "result %d" % result)
		assert_eq(player.cards.size(), owned + (0 if result == DuelSpoils.LOST else 1),
			"a loss still costs the hero's own stake")


## The creature's Darkpact on the hero's stake: lost once, whatever came.
func test_darkpact_on_the_heros_stake_is_lost_once() -> void:
	var meeting := _meeting()
	var owned := player.cards.size()
	var spoils := DuelSpoils.settle(player, meeting, _report(DuelSpoils.LOST, [_change(800, "Llanowar Elves", 0, 1)]))
	assert_eq(spoils["lost"], ["Llanowar Elves"] as Array[String])
	assert_eq(player.cards.size(), owned - 1, "the stake once, not twice")
	assert_eq(_count("Llanowar Elves"), 3)
	assert_true(_exchange(spoils).get("lost", []).is_empty(), "said once, as the stake lost")
	before_each()
	meeting = _meeting()
	spoils = DuelSpoils.settle(player, meeting, _report(DuelSpoils.DRAWN, [_change(800, "Llanowar Elves", 0, 1)]))
	assert_eq(_count("Llanowar Elves"), 3, "a draw: the creature owns it now")
	assert_eq(_exchange(spoils).get("lost", []), ["Llanowar Elves"])
	before_each()
	_no_hints()
	meeting = _meeting()
	owned = player.cards.size()
	spoils = DuelSpoils.settle(player, meeting, _report(DuelSpoils.WON, [_change(800, "Llanowar Elves", 0, 1)]))
	assert_eq(player.cards.size(), owned - 1 + (spoils["kept"] as Array).size(), "a win too")
	assert_eq(_exchange(spoils).get("lost", []), ["Llanowar Elves"])


## A Tablet on another copy of the staked card is no stake: a loss costs both.
func test_another_copy_of_the_stake_counts_apart() -> void:
	var meeting := _meeting()
	DuelSpoils.settle(player, meeting, _report(DuelSpoils.LOST, [_change(41, "Llanowar Elves", 0, 1)]))
	assert_eq(_count("Llanowar Elves"), 2, "the stake and the copy taken")
	before_each()
	_no_hints()
	meeting = _meeting()
	var stake := String((meeting["creature_ante"] as Array)[0])
	var owned := player.cards.size()
	var spoils := DuelSpoils.settle(player, meeting, _report(DuelSpoils.WON, [_change(42, stake, 1, 0)]))
	assert_eq(player.cards.size(), owned + (spoils["cards"] as Array).size() + 1,
		"another copy of the creature's stake comes on top of the stake won")


# ----------------------------------------------------- what was lent --

## The lands padding the deck to the difficulty's least and the gifts in
## play are the duel's: taken, they cost the collection nothing, and they
## are counted first.
func test_the_cards_the_duel_lent_cost_nothing() -> void:
	var meeting := _meeting()
	var dealt: Array = Array(player.deck_cards())
	dealt.append_array(["Forest", "Forest", "Mountain", "Lord of Atlantis"])
	var report := _report(DuelSpoils.DRAWN, [_change(1, "Forest", 0, 1), _change(2, "Forest", 0, 1),
		_change(3, "Mountain", 0, 1), _change(4, "Lord of Atlantis", 0, 1), _change(6, "Forest", 0, 1)],
		[[800], [900]], [dealt, []])
	var spoils := DuelSpoils.settle(player, meeting, report)
	assert_eq(_count("Forest"), 11, "two Forests were lent; the third was the hero's")
	assert_eq(_exchange(spoils).get("lost", []), ["Forest"])
	assert_eq(_exchange(spoils).get("lines", []), ["Forest is lost to the Witch."])


## "Why don't you try this deck!": the hero played a creature's deck; only
## the stake, made from the hero's own cards, is the collection's.
func test_try_this_deck_lends_the_whole_deck() -> void:
	_no_hints()
	var meeting := _meeting()
	meeting["swap_row"] = 5
	var dealt: Array = ["Llanowar Elves", "Llanowar Elves", "Swamp", "Bronze Tablet", "Llanowar Elves"]
	var report := _report(DuelSpoils.WON, [_change(3, "Llanowar Elves", 0, 1), _change(4, "Bronze Tablet", 0, 1),
		_change(800, "Llanowar Elves", 0, 1)], [[800], [900]], [dealt, []])
	var spoils := DuelSpoils.settle(player, meeting, report)
	assert_eq(_count("Bronze Tablet"), 2, "the creature's deck's Tablet, not the hero's")
	assert_eq(_count("Llanowar Elves"), 3, "the stake alone was the hero's")
	assert_eq(_exchange(spoils).get("lost", []), ["Llanowar Elves"])


# ------------------------------------------------------------ the bag --

func test_the_full_bag() -> void:
	var meeting := _meeting()
	while player.cards.size() < AdventurePlayer.BAG_MOST:
		player.cards.append({"card": "Forest", "decks": []})
	var spoils := DuelSpoils.settle(player, meeting, _report(DuelSpoils.DRAWN,
		[_change(5, "Bronze Tablet", 0, 1), _change(77, "Mox Jet", 1, 0)]))
	assert_eq(_count("Mox Jet"), 1, "the card given made room for the card taken")
	assert_eq(player.cards.size(), AdventurePlayer.BAG_MOST)
	spoils = DuelSpoils.settle(player, _meeting(), _report(DuelSpoils.DRAWN, [_change(78, "Mox Ruby", 1, 0)]))
	assert_eq(_count("Mox Ruby"), 0, "the full bag holds no more: it is lost, as a card won")
	assert_eq(_exchange(spoils).get("bag_lost", []), ["Mox Ruby"])
	var lines: Array = _exchange(spoils).get("lines", [])
	assert_eq(lines, ["You now own Mox Ruby.", "Your magic bag holds no more spells.", "Lost: Mox Ruby."])
	player.card_hold = AdventurePlayer.HOLD_UNLIMITED
	DuelSpoils.settle(player, _meeting(), _report(DuelSpoils.DRAWN, [_change(79, "Mox Emerald", 1, 0)]))
	assert_eq(_count("Mox Emerald"), 1, "no limit under Unlimited card hold")


# ------------------------------------------------------ the ante cards --

## Every card of the pool that changes an owner, by the shape of its
## changes (cards/sets/**: change_owner): each pair an exchange, each card
## settled on its own.
func test_each_ante_cards_changes() -> void:
	var shapes := {
		"Bronze Tablet, the hero's": [[_change(10, "Bronze Tablet", 0, 1), _change(11, "Hypnotic Specter", 1, 0)],
			["Hypnotic Specter"], ["Bronze Tablet"]],
		"Bronze Tablet, the creature's": [[_change(12, "Bronze Tablet", 1, 0), _change(13, "Grizzly Bears", 0, 1)],
			["Bronze Tablet"], ["Grizzly Bears"]],
		"Tempest Efreet, the hero's": [[_change(14, "Dark Ritual", 1, 0), _change(15, "Tempest Efreet", 0, 1)],
			["Dark Ritual"], ["Tempest Efreet"]],
		"Timmerian Fiends on an artifact": [[_change(16, "Jayemdae Tome", 1, 0), _change(17, "Timmerian Fiends", 0, 1)],
			["Jayemdae Tome"], ["Timmerian Fiends"]],
		"Timmerian Fiends on a token": [[_change(18, "Timmerian Fiends", 0, 1)], [], ["Timmerian Fiends"]],
		"Darkpact on an ante card not staked": [[_change(19, "Dark Ritual", 1, 0)], ["Dark Ritual"], []],
	}
	for what in shapes:
		before_each()
		player.cards.append({"card": "Tempest Efreet", "decks": [0]})
		player.cards.append({"card": "Timmerian Fiends", "decks": [0]})
		var shape: Array = shapes[what]
		var owned := player.cards.size()
		var spoils := DuelSpoils.settle(player, _meeting(), _report(DuelSpoils.DRAWN, shape[0]))
		assert_eq(_exchange(spoils).get("gained", []), shape[1], what)
		assert_eq(_exchange(spoils).get("lost", []), shape[2], what)
		assert_eq(player.cards.size(), owned + (shape[1] as Array).size() - (shape[2] as Array).size(), what)


## THE ANTE AS ON PAPER (the owner's ruling of 2026-11-29, "Yes, follow the
## paper"): the winner takes every card in both ante piles as they stand at
## the end — what Contract from Below, Demonic Attorney, Rebirth, Timmerian
## Fiends' or Amulet of Quoz's "ante the top card" put there too; a draw gives
## each its own back. [param hero] and [param creature] the piles at the end,
## `[id, name]` each (the stakes 800 and 900).
func _pile(report: DuelReport, hero: Array, creature: Array) -> DuelReport:
	report.ante = [[], []]
	report.ante_ids = [[], []]
	for pid in 2:
		for card in [hero, creature][pid]:
			(report.ante[pid] as Array).append(String((card as Array)[1]))
			(report.ante_ids[pid] as Array).append(int((card as Array)[0]))
	return report


func test_the_ante_pile_is_settled_as_on_paper() -> void:
	var meeting := _meeting()
	var stake := String((meeting["creature_ante"] as Array)[0])
	var hero := [[800, "Llanowar Elves"], [810, "Grizzly Bears"]]   # the stake, and a Contract's card
	var creature := [[900, stake], [910, "Hill Giant"]]           # the stake, and an Attorney's card
	var owned := player.cards.size()
	var spoils := DuelSpoils.settle(player, meeting, _pile(_report(DuelSpoils.LOST), hero, creature))
	assert_eq(spoils["lost"], ["Llanowar Elves", "Grizzly Bears"] as Array[String], "the hero's whole pile")
	assert_eq(player.cards.size(), owned - 2)
	assert_eq(_count("Hill Giant"), 0, "the creature's pile stays its own")
	before_each()
	_no_hints()
	meeting = _meeting()
	stake = String((meeting["creature_ante"] as Array)[0])
	creature = [[900, stake], [910, "Hill Giant"]]
	owned = player.cards.size()
	spoils = DuelSpoils.settle(player, meeting, _pile(_report(DuelSpoils.WON), hero, creature))
	var won: Array = spoils["cards"]
	assert_eq(String(won[0]), stake, "the stake first among the cards won")
	assert_true("Hill Giant" in won, "the card the duel put in the ante, won with it: %s" % [won])
	assert_eq(player.cards.size(), owned + won.size(), "each once")
	assert_eq(_count("Llanowar Elves"), 4, "a win loses nothing")
	before_each()
	meeting = _meeting()
	stake = String((meeting["creature_ante"] as Array)[0])
	var cards := player.cards.duplicate(true)
	spoils = DuelSpoils.settle(player, meeting, _pile(_report(DuelSpoils.DRAWN), hero, [[900, stake], [910, "Hill Giant"]]))
	assert_eq(player.cards, cards, "a draw: each takes back their own ante")


## Jeweled Bird replaces a stake: the stake left the ante, the Bird is in it.
func test_jeweled_bird_replaces_the_stake() -> void:
	player.cards.append({"card": "Jeweled Bird", "decks": [0]})
	var meeting := _meeting()
	var spoils := DuelSpoils.settle(player, meeting, _pile(_report(DuelSpoils.LOST), [[811, "Jeweled Bird"]], []))
	assert_eq(spoils["lost"], ["Jeweled Bird"] as Array[String])
	assert_eq(_count("Llanowar Elves"), 4, "the stake left the ante: kept")
	assert_eq(_count("Jeweled Bird"), 0)
	# The creature's Bird: its stake not won, the Bird won.
	before_each()
	_no_hints()
	meeting = _meeting()
	var stake := String((meeting["creature_ante"] as Array)[0])
	var owned := player.cards.size()
	var had := _count(stake)
	spoils = DuelSpoils.settle(player, meeting, _pile(_report(DuelSpoils.WON), [[800, "Llanowar Elves"]],
		[[911, "Jeweled Bird"]]))
	var won: Array = spoils["cards"]
	assert_true("Jeweled Bird" in won, "%s" % [won])
	assert_eq(_count("Jeweled Bird"), 1)
	assert_eq(player.cards.size(), owned + won.size())
	assert_eq(_count(stake), had + won.count(stake), "the stake that left the ante is not won as the stake")


## The ante is the winner's whichever is taken, the cards or the clue.
func test_the_clue_keeps_the_ante() -> void:
	for slot in player.world.encounters:
		(slot as Dictionary)["clues"] = 0
	var meeting := _meeting()
	var stake := String((meeting["creature_ante"] as Array)[0])
	var had := _count(stake)
	var spoils := DuelSpoils.settle(player, meeting, _pile(_report(DuelSpoils.WON), [[800, "Llanowar Elves"]],
		[[900, stake], [910, "Hill Giant"]]))
	assert_true(bool(spoils["asks"]))
	DuelSpoils.choose(player, meeting, spoils, false)
	assert_eq(_count(stake), had + 1, "the stake kept with the clue")
	assert_eq(_count("Hill Giant"), 1, "and the card the duel put in the ante")


## The hero's Darkpact on the creature's stake, then the duel lost: the
## stake the hero's (it left the ante), the hero's whole pile the creature's —
## its own stake and the top card the Darkpact put in.
func test_darkpact_and_the_pile() -> void:
	var meeting := _meeting()
	var stake := String((meeting["creature_ante"] as Array)[0])
	var had := _count(stake)
	var report := _pile(_report(DuelSpoils.LOST, [_change(900, stake, 1, 0)]),
		[[800, "Llanowar Elves"], [812, "Giant Growth"]], [])
	var spoils := DuelSpoils.settle(player, meeting, report)
	assert_eq(_count(stake), had + 1)
	assert_eq(spoils["lost"], ["Llanowar Elves", "Giant Growth"] as Array[String])
	assert_eq(_count("Giant Growth"), 1)


## A basic land padding the deck, anted by a Contract from Below, is the
## duel's: lost, it costs nothing.
func test_a_lent_card_in_the_pile_costs_nothing() -> void:
	var meeting := _meeting()
	var dealt: Array = Array(player.deck_cards())
	dealt.append("Swamp")
	var report := _pile(_report(DuelSpoils.LOST, [], [[800], [900]], [dealt, []]),
		[[800, "Llanowar Elves"], [813, "Swamp"]], [])
	var spoils := DuelSpoils.settle(player, meeting, report)
	assert_eq(spoils["lost"], ["Llanowar Elves"] as Array[String], "the lent Swamp is no card of the hero's")


# ------------------------------------------------ a real Darkpact duel --

## The hero's Darkpact in the meeting's own duel, on the creature's stake
## (its id read off the ante as dealt): the stake gained once on a win.
func test_a_darkpact_played_on_the_creatures_stake() -> void:
	_no_hints()
	var meeting := _meeting()
	var config := CreatureMeeting.duel_config(player, meeting)
	config.lives = [20, 20]
	config.first_player = 0
	config.rng_seed = 2611
	var duel: HeadlessDuel = await HeadlessDuel.begin(config)
	var game := duel.game
	var stakes := DuelReport.stakes_of(game)
	var guard := 0
	while game.current_step() != Mtg.Step.MAIN1 and guard < 50:
		game.pass_priority(game.priority_player)
		guard += 1
	var staked: CardInstance = game.players[1].ante[0]
	assert_eq((stakes[1] as Array), [staked.id], "the creature's stake as dealt")
	var pact := CardInstance.new(CardRegistry.get_card("Darkpact"), game._next_instance_id, 0)
	game._next_instance_id += 1
	game._instances[pact.id] = pact
	pact.zone = Mtg.Zone.HAND
	game.players[0].hand.append(pact)
	game.players[0].mana_pool.add(Mtg.ManaColor.B, 3)
	assert_eq(game.cast_spell(0, pact, [TargetRef.card(staked)]), "")
	guard = 0
	while not game.stack.is_empty() and guard < 20:
		game.pass_priority(game.priority_player)
		guard += 1
	assert_eq(staked.owner_id, 0, "the hero owns the stake")
	game.concede(1)
	var report := duel.report()
	report.stakes = stakes
	var owned := player.cards.size()
	var spoils := DuelSpoils.settle(player, meeting, report)
	assert_eq(_exchange(spoils).get("gained", []), [staked.printed_data.card_name])
	assert_eq(player.cards.size(), owned + (spoils["cards"] as Array).size(), "the stake once")


# ------------------------------------------ the paper ante, played for real --

## The meeting's own duel dealt headless, the hero first, a deck of 30 (no
## land lent); [param act] run in the hero's first main phase on the game;
## then the creature concedes ([param hero_wins]) or the hero does. The
## stakes as dealt are read off the ante, as the world's host reads them.
func _duel_with(meeting: Dictionary, act: Callable, hero_wins: bool) -> DuelReport:
	var config := CreatureMeeting.duel_config(player, meeting)
	config.lives = [20, 20]
	config.first_player = 0
	config.rng_seed = 3011
	var duel: HeadlessDuel = await HeadlessDuel.begin(config)
	var game := duel.game
	var stakes := DuelReport.stakes_of(game)
	var guard := 0
	while game.current_step() != Mtg.Step.MAIN1 and guard < 50:
		game.pass_priority(game.priority_player)
		guard += 1
	act.call(game)
	guard = 0
	while not game.stack.is_empty() and guard < 20:
		game.pass_priority(game.priority_player)
		guard += 1
	game.concede(1 if hero_wins else 0)
	var report := duel.report()
	report.stakes = stakes
	return report


func _thirty() -> void:
	var names := _green_deck()
	for i in 6:
		names.append("Forest")
	_deck(names)


## Demonic Attorney: each player antes the top card of their library — the
## loser loses both its cards, the winner wins both of the other's.
func test_demonic_attorney_played_for_real() -> void:
	for hero_wins in [false, true]:
		before_each()
		_thirty()
		_no_hints()
		var meeting := _meeting()
		var tops: Array[String] = []
		var report := await _duel_with(meeting, func(game: MtgGame) -> void:
			var attorney := CardInstance.new(CardRegistry.get_card("Demonic Attorney"), game._next_instance_id, 0)
			game._next_instance_id += 1
			game._instances[attorney.id] = attorney
			attorney.zone = Mtg.Zone.HAND
			game.players[0].hand.append(attorney)
			tops.append(game.players[0].library.back().printed_data.card_name)
			tops.append(game.players[1].library.back().printed_data.card_name)
			game.players[0].mana_pool.add(Mtg.ManaColor.B, 2)
			game.players[0].mana_pool.add(Mtg.ManaColor.C, 1)
			assert_eq(game.cast_spell(0, attorney, []), ""), hero_wins)
		assert_eq((report.ante[0] as Array).size(), 2, "the stake and the top card: %s" % [report.ante])
		var owned := player.cards.size()
		var spoils := DuelSpoils.settle(player, meeting, report)
		if hero_wins:
			var won: Array = spoils["cards"]
			assert_true(tops[1] in won, "the creature's top card won: %s" % [won])
			assert_eq(player.cards.size(), owned + won.size())
		else:
			assert_eq(spoils["lost"], ["Llanowar Elves", tops[0]] as Array[String])
			assert_eq(player.cards.size(), owned - 2)


## Jeweled Bird: "Ante this artifact … put all other cards you own from the
## ante into your graveyard" — the duel lost, the Bird goes, the stake stays.
func test_jeweled_bird_played_for_real() -> void:
	_thirty()
	player.cards.append({"card": "Jeweled Bird", "decks": [0]})
	var meeting := _meeting()
	var report := await _duel_with(meeting, func(game: MtgGame) -> void:
		var bird: CardInstance = null
		for pile: Array in [game.players[0].hand, game.players[0].library]:
			for inst: CardInstance in pile:
				if inst.data.card_name == "Jeweled Bird":
					bird = inst
			if bird != null:
				pile.erase(bird)
				break
		game._put_on_battlefield(bird, 0)
		bird.summoning_sick = false
		assert_eq(game.activate_ability(0, bird, 0, []), ""), false)
	assert_eq(report.ante[0], ["Jeweled Bird"] as Array[String], "the Bird replaced the stake")
	var spoils := DuelSpoils.settle(player, meeting, report)
	assert_eq(spoils["lost"], ["Jeweled Bird"] as Array[String])
	assert_eq(_count("Llanowar Elves"), 4, "the stake left the ante: kept")
	assert_eq(_count("Jeweled Bird"), 0)


## A DARKPACT IS A SWAP (a player, 2026-12-23: "When I swap a card with my
## opponent's ante, it adds it to my ante instead"): the hero's top card lies
## in the creature's ante, and is the creature's. Won, the hero takes it back
## with the pile; lost, it is gone with the hero's stake; the creature's stake
## is the hero's either way.
func test_a_darkpact_swap_played_for_real() -> void:
	for hero_wins in [false, true]:
		before_each()
		_thirty()
		_no_hints()
		var meeting := _meeting()
		var stake := String((meeting["creature_ante"] as Array)[0])
		var tops: Array[String] = []
		var report := await _duel_with(meeting, func(game: MtgGame) -> void:
			var pact := CardInstance.new(CardRegistry.get_card("Darkpact"), game._next_instance_id, 0)
			game._next_instance_id += 1
			game._instances[pact.id] = pact
			pact.zone = Mtg.Zone.HAND
			game.players[0].hand.append(pact)
			tops.append(game.players[0].library.back().printed_data.card_name)
			game.players[0].mana_pool.add(Mtg.ManaColor.B, 3)
			assert_eq(game.cast_spell(0, pact, [TargetRef.card(game.players[1].ante[0])]), ""), hero_wins)
		assert_eq(report.ante, [["Llanowar Elves"], [tops[0]]], "each side one card, the hero's top card on theirs")
		var owned := player.cards.size()
		var had := _count(stake)
		var top_had := _count(tops[0])
		var spoils := DuelSpoils.settle(player, meeting, report)
		assert_eq(_exchange(spoils).get("gained", []), [stake], "won %s: the stake taken" % hero_wins)
		assert_eq(_count(stake), had + 1)
		if hero_wins:
			assert_eq(_count(tops[0]), top_had, "the top card won back")
			assert_eq(_exchange(spoils).get("lost", []), [], "and not called lost")
			assert_eq(player.cards.size(), owned + (spoils["cards"] as Array).size())
		else:
			assert_eq(_count(tops[0]), top_had - (2 if tops[0] == "Llanowar Elves" else 1), "the top card lost")
			assert_eq(player.cards.size(), owned - 2 + 1, "the stake and the top card for the one taken")
