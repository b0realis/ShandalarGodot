extends GutTest
## EVERY ADVENTURE DUEL SETTLES ITS OWNER CHANGES THE SAME WAY (the owner's
## player report of 2026-11-29; [method DuelSpoils.settle_exchanges]): a
## ruled town's ([RuledTowns]), a lair's ([LairDuels]), a castle's or a
## dungeon's room ([DungeonDuels] — no ante of the creature's, but an
## exchange still counts), the final battle ([FinalBattle]) — each a win, a
## loss and a draw, the stakes never counted twice.

var base: Dictionary
var player: AdventurePlayer


func before_all() -> void:
	var setup := AdventureSetup.new()
	setup.player_name = "Town Tablet"
	setup.color = "white"
	setup.difficulty = 0
	setup.walker = "male"
	setup.seed_text = "13579"
	var record := setup.resolve({})
	var hero := AdventurePlayer.begin(record, AdventureSetup.make_world(record))
	base = JSON.parse_string(JSON.stringify(hero.to_dict()))


func before_each() -> void:
	RuledTowns.forget()
	player = AdventurePlayer.from_dict(JSON.parse_string(JSON.stringify(base)))
	player.monsters = []
	player.siege_timer = 0
	player.dice = 4242
	player.cards = []
	for card_name in ["Plains", "Plains", "Plains", "Plains", "Plains", "Plains", "Plains", "Plains",
			"Plains", "Plains", "Savannah Lions", "White Knight", "Swords to Plowshares", "Serra Angel",
			"Healing Salve", "Benalish Hero", "Bronze Tablet"]:
		player.cards.append({"card": card_name, "decks": [0]})
	player.current_deck = 0


func _count(card_name: String) -> int:
	var n := 0
	for entry in player.cards:
		if String((entry as Dictionary)["card"]) == card_name:
			n += 1
	return n


func _change(id: int, card_name: String, from: int, to: int) -> Dictionary:
	return {"id": id, "card": card_name, "from": from, "to": to}


func _report(result: int, changes: Array, stakes: Array = [[800], [900]]) -> DuelReport:
	var report := DuelReport.new()
	report.finished = true
	report.result = result
	report.winner = {1: 0, 0: 1}.get(result, -1)
	report.lives_start = [5, 6] as Array[int]
	report.lives_end = [5, 0] as Array[int]
	for change in changes:
		report.owner_changes.append(change as Dictionary)
	report.stakes = stakes
	report.dealt = [Array(player.deck_cards()), []]
	return report


## The Tablet given for the creature's Mox.
func _tablet() -> Array:
	return [_change(5, "Bronze Tablet", 0, 1), _change(77, "Mox Pearl", 1, 0)]


func _first_town() -> int:
	for slot in player.world.sites.size():
		if int(player.world.sites[slot]["type"]) == ShandalarWorld.TOWN:
			return slot
	return -1


# ------------------------------------------------------- a ruled town --

func test_a_ruled_towns_duel() -> void:
	for result in [RuledTowns.WON, RuledTowns.LOST, RuledTowns.DRAWN]:
		before_each()
		var town := _first_town()
		TownStatus.take(player.world, town, 4)
		var met := RuledTowns.meeting(player, RuledTowns.enter(player, town))
		var out := RuledTowns.settle(player, met, _report(result, _tablet()))
		assert_eq(_count("Bronze Tablet"), 0, "result %d" % result)
		assert_eq(_count("Mox Pearl"), 1, "result %d" % result)
		var lines: Array = (out.get("exchange", {}) as Dictionary).get("lines", [])
		assert_true("You now own Mox Pearl." in lines, "%s" % [lines])


## The town's creature's stake taken by the hero's Darkpact: the prize once.
func test_a_ruled_towns_stake_taken_by_darkpact() -> void:
	var town := _first_town()
	TownStatus.take(player.world, town, 4)
	var met := RuledTowns.meeting(player, RuledTowns.enter(player, town))
	var stakes: Array = met.get("creature_ante", [])
	assert_false(stakes.is_empty(), "the creature stakes a card")
	var prize := String(stakes[0])
	var had := _count(prize)
	var out := RuledTowns.settle(player, met, _report(RuledTowns.WON, [_change(900, prize, 1, 0)]))
	assert_eq(_count(prize), had + 1, "once")
	assert_eq(String(out["card"]), prize, "still the town's prize")


# --------------------------------------------------------------- a lair --

func test_a_lairs_duel() -> void:
	var setup := {"rares": ["Shivan Dragon", "Mox Jet"], "row": 1}
	var owned := player.cards.size()
	var out := LairDuels.settle(player, setup, _report(LairDuels.WON, [_change(901, "Mox Jet", 1, 0)], [[], [900, 901]]))
	assert_eq(_count("Mox Jet"), 1, "a rare of the hoard taken by Darkpact: once")
	assert_eq(_count("Shivan Dragon"), 1)
	assert_eq(player.cards.size(), owned + 2)
	assert_eq(out["kept"], ["Shivan Dragon", "Mox Jet"] as Array[String])
	for result in [LairDuels.LOST, LairDuels.DRAWN]:
		before_each()
		out = LairDuels.settle(player, setup, _report(result, _tablet(), [[], [900, 901]]))
		assert_eq(_count("Bronze Tablet"), 0, "result %d" % result)
		assert_eq(_count("Mox Pearl"), 1, "result %d" % result)
		assert_eq(out["cards"], [], "no hoard but on a win")


# ------------------------------------------------------- a dungeon room --

func _run() -> Dictionary:
	return {"index": 7, "castle": false, "color": 3, "rules": 1, "monsters": [22, 23, 24, 25, 26],
		"life_pool": 0, "dice_card": "", "card_in_effect": -1}


func test_a_dungeon_rooms_duel() -> void:
	for result in [DungeonDuels.WON, DungeonDuels.LOST, DungeonDuels.DRAWN]:
		before_each()
		var run := _run()
		var duel := DungeonDuels.setup(player, run, 0)
		assert_true(DungeonDuels.draw_stake(player, duel))
		_stake(duel, "Serra Angel")
		var out := DungeonDuels.settle(player, run, duel, _report(result, _tablet()))
		assert_eq(_count("Bronze Tablet"), 0, "result %d" % result)
		assert_eq(_count("Mox Pearl"), 1, "no ante of the creature's, but the exchange counts (result %d)" % result)
		assert_eq(_count("Serra Angel"), 0 if result == DungeonDuels.LOST else 1, "the stake as ever")
		var lines: Array = (out.get("exchange", {}) as Dictionary).get("lines", [])
		assert_true("You now own Mox Pearl." in lines, "%s" % [lines])


## The room's creature's Darkpact on the hero's stake, the room lost: once.
func test_a_dungeon_stake_taken_by_darkpact() -> void:
	var run := _run()
	var duel := DungeonDuels.setup(player, run, 0)
	assert_true(DungeonDuels.draw_stake(player, duel))
	_stake(duel, "Serra Angel")
	var owned := player.cards.size()
	var out := DungeonDuels.settle(player, run, duel, _report(DungeonDuels.LOST, [_change(800, "Serra Angel", 0, 1)]))
	assert_eq(out["lost"], ["Serra Angel"] as Array[String])
	assert_eq(player.cards.size(), owned - 1)


## The room's stake made [param card_name] (its copy in the bag).
func _stake(duel: Dictionary, card_name: String) -> void:
	for i in player.cards.size():
		if String(player.cards[i]["card"]) == card_name:
			duel["hero_ante"] = [card_name] as Array[String]
			duel["hero_ante_at"] = [i] as Array[int]
			return


# ----------------------------------------------------- the final battle --

func test_the_final_battle() -> void:
	var out := FinalBattle.settle(player, _report(DuelReport.LOSS, _tablet(), [[], []]))
	assert_eq(_count("Bronze Tablet"), 0)
	assert_eq(_count("Mox Pearl"), 1)
	assert_eq(((out.get("exchange", {}) as Dictionary).get("gained", [])), ["Mox Pearl"])


# ------------------------------------------------- the ante as on paper --

## [param report]'s ante piles at the end: `[id, name]` each.
func _pile(report: DuelReport, hero: Array, creature: Array) -> DuelReport:
	report.ante = [[], []]
	report.ante_ids = [[], []]
	for pid in 2:
		for card in [hero, creature][pid]:
			(report.ante[pid] as Array).append(String((card as Array)[1]))
			(report.ante_ids[pid] as Array).append(int((card as Array)[0]))
	return report


## A ruled town: the hero's whole pile lost on a loss; on a win the
## creature's whole pile won, each card in the bag and in no deck, as every
## prize (issue #38).
func test_a_ruled_towns_pile() -> void:
	var town := _first_town()
	TownStatus.take(player.world, town, 4)
	var met := RuledTowns.meeting(player, RuledTowns.enter(player, town))
	var staked: Array = met["hero_ante"]
	var hero: Array = []
	for n in staked.size():
		hero.append([800 + n, String(staked[n])])
	hero.append([810, "Healing Salve"])
	var out := RuledTowns.settle(player, met, _pile(_report(RuledTowns.LOST, [], [[800, 801, 802], [900]]), hero, []))
	var lost: Array = Array(staked)
	lost.append("Healing Salve")
	assert_eq(Array(out["lost"]), lost)
	before_each()
	TownStatus.take(player.world, town, 4)
	met = RuledTowns.meeting(player, RuledTowns.enter(player, town))
	var prize := String((met["creature_ante"] as Array)[0])
	out = RuledTowns.settle(player, met, _pile(_report(RuledTowns.WON, [], [[800], [900]]), [],
		[[900, prize], [910, "Mox Jet"]]))
	assert_eq(String(out["card"]), prize)
	assert_eq(out.get("more", []), ["Mox Jet"])
	for card_name in [prize, "Mox Jet"]:
		assert_eq(player.cards[_last(card_name)], {"card": card_name, "decks": []}, "%s in no deck" % card_name)


func _last(card_name: String) -> int:
	for i in range(player.cards.size() - 1, -1, -1):
		if String(player.cards[i]["card"]) == card_name:
			return i
	return -1


## A lair: the hoard is the creature's pile — a rare that left it is not won,
## a card the duel put in it is; the hero's own pile (it staked nothing, but
## a Contract from Below stakes) is lost on a loss.
func test_a_lairs_pile() -> void:
	var setup := {"rares": ["Shivan Dragon", "Mox Jet"], "row": 1}
	var out := LairDuels.settle(player, setup, _pile(_report(LairDuels.WON, [], [[], [900, 901]]), [],
		[[900, "Shivan Dragon"], [911, "Hill Giant"]]))
	assert_eq(out["cards"], ["Shivan Dragon", "Hill Giant"] as Array[String])
	assert_eq(out["kept"], ["Shivan Dragon", "Hill Giant"] as Array[String])
	assert_eq(_count("Mox Jet"), 0, "it left the ante")
	before_each()
	out = LairDuels.settle(player, setup, _pile(_report(LairDuels.LOST, [], [[], [900, 901]]), [[812, "Serra Angel"]],
		[[900, "Shivan Dragon"], [901, "Mox Jet"]]))
	assert_eq(out["lost"], ["Serra Angel"] as Array[String])
	assert_eq(_count("Serra Angel"), 0)
	assert_eq(_count("Shivan Dragon"), 0)


## A dungeon's room: the hero's pile lost on a loss (the stake and what the
## duel put in); on a win the creature's pile, should the duel have put a
## card there, won, said in the board's box.
func test_a_dungeon_rooms_pile() -> void:
	var run := _run()
	var duel := DungeonDuels.setup(player, run, 0)
	assert_true(DungeonDuels.draw_stake(player, duel))
	_stake(duel, "Serra Angel")
	var out := DungeonDuels.settle(player, run, duel, _pile(_report(DungeonDuels.LOST, []),
		[[800, "Serra Angel"], [812, "White Knight"]], []))
	assert_eq(out["lost"], ["Serra Angel", "White Knight"] as Array[String])
	before_each()
	run = _run()
	duel = DungeonDuels.setup(player, run, 0)
	assert_true(DungeonDuels.draw_stake(player, duel))
	_stake(duel, "Serra Angel")
	out = DungeonDuels.settle(player, run, duel, _pile(_report(DungeonDuels.WON, []),
		[[800, "Serra Angel"]], [[911, "Hill Giant"]]))
	assert_eq(_count("Hill Giant"), 1)
	assert_eq(_count("Serra Angel"), 1)
	var lines: Array = (out.get("exchange", {}) as Dictionary).get("won_lines", [])
	assert_eq(lines, ["You win Hill Giant from the ante."])
