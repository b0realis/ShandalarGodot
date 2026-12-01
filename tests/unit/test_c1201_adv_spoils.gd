extends GutTest
## THE ANTE'S CARDS SAID WHERE THEY ARE WON (the campaign of 2026-12-01,
## hunter "adventure" 2 and 3; the ante as on paper, the owner's ruling of
## 2026-11-29: the winner takes every card in both piles):
##  - 2: a henchman gives no spoils, but its pile still gave the hero its
##    cards, joined to the collection (or lost to a full bag) without a
##    word — [method DuelSpoils.settle] now shows them as cards won;
##  - 3: at a dungeon clue the stake is the hero's whichever is taken, so
##    the question was asked over cards it could not forfeit: it is asked
##    only when a card drawn is at stake, and with none the clue is taken.

const SUMMONER := 27   # a henchman (kind 11): stakes nothing, gives no spoils
const WITCH := 1

var base: Dictionary
var player: AdventurePlayer


func before_all() -> void:
	var setup := AdventureSetup.new()
	setup.player_name = "Ante Keeper"
	setup.color = "green"
	setup.difficulty = 0
	setup.walker = "male"
	setup.seed_text = "1201"
	var record := setup.resolve({})
	var hero := AdventurePlayer.begin(record, AdventureSetup.make_world(record))
	base = JSON.parse_string(JSON.stringify(hero.to_dict()))


func before_each() -> void:
	player = AdventurePlayer.from_dict(JSON.parse_string(JSON.stringify(base)))
	player.monsters = []
	player.monster_timer = 4   # never a special meeting
	player.cards = []
	for card_name in ["Forest", "Forest", "Forest", "Forest", "Forest", "Forest", "Forest", "Forest",
			"Llanowar Elves", "Llanowar Elves", "Grizzly Bears", "Grizzly Bears", "Giant Growth"]:
		player.cards.append({"card": card_name, "decks": [0]})
	player.current_deck = 0


func _hints(clues: int) -> void:
	for slot in player.world.encounters:
		(slot as Dictionary)["clues"] = clues


func _count(card_name: String) -> int:
	var n := 0
	for entry in player.cards:
		if String((entry as Dictionary)["card"]) == card_name:
			n += 1
	return n


func _full_bag() -> void:
	while player.cards.size() < AdventurePlayer.BAG_MOST:
		player.cards.append({"card": "Plains", "decks": []})


## A won duel's report with both piles at the end: [param hero] and
## [param creature] each `[[id, name], …]`; the stakes as dealt the hero's
## 800 and, when [param staked], the creature's 900.
func _won(hero: Array, creature: Array, staked := true) -> DuelReport:
	var report := DuelReport.new()
	report.finished = true
	report.result = DuelSpoils.WON
	report.winner = 0
	report.lives_start = [5, 6] as Array[int]
	report.lives_end = [5, 0] as Array[int]
	report.hero_life = 5
	report.stakes = [[800], [900] if staked else []]
	report.dealt = [Array(player.deck_cards()), []]
	report.ante = [[], []]
	report.ante_ids = [[], []]
	for pid in 2:
		for card in [hero, creature][pid]:
			(report.ante[pid] as Array).append(String((card as Array)[1]))
			(report.ante_ids[pid] as Array).append(int((card as Array)[0]))
	return report


func _meeting(row: int) -> Dictionary:
	return CreatureMeeting.meet(player, row, 1)


# ------------------------------------------------------- 2: the henchman --

func test_a_henchmans_pile_is_shown_as_cards_won() -> void:
	assert_eq(CreatureBook.kind(SUMMONER), CreatureBook.HENCHMAN)
	_hints(7)
	var meeting := _meeting(SUMMONER)
	assert_true((meeting["creature_ante"] as Array).is_empty(), "a henchman stakes nothing")
	var stake := String((meeting["hero_ante"] as Array)[0])
	var owned := player.cards.size()
	# The hero's Demonic Attorney: both ante the top card of their library.
	var spoils := DuelSpoils.settle(player, meeting, _won([[800, stake]], [[910, "Drain Life"]], false))
	assert_eq(_count("Drain Life"), 1, "the henchman's pile is the hero's, once")
	assert_eq(player.cards.size(), owned + 1)
	assert_eq(spoils["cards"], ["Drain Life"] as Array[String], "and shown as a card won")
	assert_eq(spoils["picks"], [1] as Array[int], "the hero's already: not given again")
	assert_eq(spoils["kept"], ["Drain Life"] as Array[String])
	assert_eq(spoils["took"], "cards")
	assert_eq(spoils["words"], ["Defeated a Summoner.", DuelSpoils.WON_ANTE] as Array[String])
	assert_eq(spoils["amulet"], "", "still no spoils of its own")
	assert_eq(int(spoils["hint"]), -1, "and no clue")


func test_a_henchmans_pile_the_full_bag_loses_is_named() -> void:
	_hints(7)
	var meeting := _meeting(SUMMONER)
	var stake := String((meeting["hero_ante"] as Array)[0])
	_full_bag()
	var spoils := DuelSpoils.settle(player, meeting, _won([[800, stake]], [[910, "Drain Life"]], false))
	assert_eq(_count("Drain Life"), 0, "the full bag cannot hold it")
	assert_eq(player.cards.size(), AdventurePlayer.BAG_MOST)
	assert_eq(spoils["cards"], ["Drain Life"] as Array[String])
	assert_eq(spoils["picks"], [2] as Array[int])
	assert_eq(spoils["bag_lost"], ["Drain Life"] as Array[String], "said lost")


func test_a_henchman_whose_pile_gave_nothing_says_only_the_log() -> void:
	var meeting := _meeting(SUMMONER)
	var stake := String((meeting["hero_ante"] as Array)[0])
	var owned := player.cards.size()
	var spoils := DuelSpoils.settle(player, meeting, _won([[800, stake]], [], false))
	assert_eq(player.cards.size(), owned)
	assert_true((spoils["cards"] as Array).is_empty())
	assert_eq(spoils["took"], "")
	assert_eq(spoils["words"], ["Defeated a Summoner."] as Array[String])


# --------------------------------------------------------- 3: the clue --

## The creature's budget spent on its stake alone (strength 1): no card
## drawn to forfeit — no question, the clue taken, the stake kept.
func test_the_clue_over_the_ante_alone_is_taken_unasked() -> void:
	_hints(0)
	var meeting := _meeting(WITCH)
	meeting["strength"] = 1
	var stake := String((meeting["creature_ante"] as Array)[0])
	var mine := String((meeting["hero_ante"] as Array)[0])
	var had := _count(stake)
	var spoils := DuelSpoils.settle(player, meeting, _won([[800, mine]], [[900, stake]]))
	var hint := int(spoils["hint"])
	assert_gte(hint, 0, "a clue to give")
	assert_eq(spoils["cards"], [stake] as Array[String], "the stake alone")
	assert_eq(spoils["picks"], [1] as Array[int])
	assert_false(bool(spoils["asks"]), "nothing to forfeit: no question")
	assert_eq(spoils["took"], "clue", "the clue taken")
	assert_ne(int(player.world.encounters[hint]["clues"]), 0, "a clue learned")
	assert_eq(int(player.world.encounters[hint].get("rules", 0)) & WorldClues.CARDS_TAKEN, 0, "no cards-taken mark")
	assert_eq((spoils["clue"] as Array)[0], WorldClues.title(hint, player.world))
	assert_eq(_count(stake), had + 1, "the ante kept with it, once")
	assert_eq(spoils["words"], [DuelSpoils.WON_ANTE] as Array[String])
	assert_false(spoils["plaque"].is_empty(), "the plaque for the clue's page")
	DuelSpoils.choose(player, meeting, spoils, true)
	assert_eq(spoils["took"], "clue", "nothing left to choose")


## Cards drawn beside the stake: the question, which forfeits the drawn
## cards alone; the stake the hero's either way.
func test_the_clue_question_forfeits_only_the_cards_drawn() -> void:
	_hints(0)
	var meeting := _meeting(WITCH)
	meeting["strength"] = 12
	var stake := String((meeting["creature_ante"] as Array)[0])
	var mine := String((meeting["hero_ante"] as Array)[0])
	var had := _count(stake)
	var owned := player.cards.size()
	var spoils := DuelSpoils.settle(player, meeting, _won([[800, mine]], [[900, stake]]))
	assert_true(bool(spoils["asks"]), "a card drawn at stake: the question")
	var picks: Array = spoils["picks"]
	assert_eq(int(picks[0]), 1, "the stake the hero's already")
	assert_true(picks.has(0), "cards drawn to give")
	assert_eq(_count(stake), had + 1, "the stake joined at once")
	DuelSpoils.choose(player, meeting, spoils, false)
	assert_eq(spoils["took"], "clue")
	assert_eq(player.cards.size(), owned + 1, "the clue: the drawn cards forfeited, the stake kept")
